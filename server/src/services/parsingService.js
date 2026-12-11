const chrono = require('chrono-node');

const EFFORT_REGEX = /(?:~|\bapprox(?:imately)?\s*)?(\d+(?:\.\d+)?)\s*(?:hours?|hrs?|h)\b/i;
const AMBIGUOUS_DATE_REGEX = /\b([0-1]?[0-9])[/-]([0-3]?[0-9])\b/;
const KNOWN_SUBJECTS_REGEX = /\b(DBMS|OS|ML|DAA|AI|CN|DSA|OOP|Physics|Chemistry|Maths|Mathematics|Economics|Biology|History|English)\b/i;

function getZonedWallClockParts(date, timeZone) {
  const dtf = new Intl.DateTimeFormat('en-US', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  });
  const parts = dtf.formatToParts(date);
  const map = {};
  for (const part of parts) {
    if (part.type !== 'literal') {
      map[part.type] = parseInt(part.value, 10);
    }
  }
  return {
    year: map.year,
    month: map.month,
    day: map.day,
    hour: map.hour === 24 ? 0 : map.hour,
    minute: map.minute,
    second: map.second,
  };
}

function getTimeZoneOffsetMinutes(date, timeZone) {
  const parts = getZonedWallClockParts(date, timeZone);
  const asUtcMs = Date.UTC(
    parts.year,
    parts.month - 1,
    parts.day,
    parts.hour,
    parts.minute,
    parts.second
  );
  return Math.round((asUtcMs - date.getTime()) / 60000);
}

function zonedWallClockToUtc({ year, month, day, hour, minute, second = 0 }, timeZone) {
  const naiveUtcMs = Date.UTC(year, month - 1, day, hour, minute, second, 0);
  const offset1 = getTimeZoneOffsetMinutes(new Date(naiveUtcMs), timeZone);
  const candidate1 = new Date(naiveUtcMs - offset1 * 60000);
  const offset2 = getTimeZoneOffsetMinutes(candidate1, timeZone);
  const candidate2 = new Date(naiveUtcMs - offset2 * 60000);

  // Round-trip validate that candidate2 represents the requested wall-clock time.
  // If it does not match, the requested time falls inside a spring-forward DST gap
  // (nonexistent local time); advance forward into the post-transition offset.
  const roundTrip = getZonedWallClockParts(candidate2, timeZone);
  const matchesWallClock =
    roundTrip.year === year &&
    roundTrip.month === month &&
    roundTrip.day === day &&
    roundTrip.hour === hour &&
    roundTrip.minute === minute;

  if (!matchesWallClock) {
    const preTransitionOffset = Math.min(offset1, offset2);
    return new Date(naiveUtcMs - preTransitionOffset * 60000);
  }

  return candidate2;
}

/**
 * Parses natural-language deadline text.
 * Implements day-first convention (chrono.en.GB) and IANA timezone-aware date/time handling.
 *
 * @param {string} text - Raw natural language input from student
 * @param {object} [options]
 * @param {Date} [options.referenceDate] - Baseline UTC instant (default: NOW)
 * @param {string} [options.timezone] - Optional IANA timezone (e.g. 'Asia/Kolkata', 'America/New_York')
 * @returns {object} preview object containing title, subject, dueAt, hasDueTime, effortHours, and warnings
 */
function parseDeadlineText(text, options = {}) {
  if (!text || typeof text !== 'string') {
    return {
      title: '',
      subject: null,
      dueAt: null,
      hasDueTime: false,
      effortHours: null,
      warnings: ['Empty input text'],
    };
  }

  const warnings = [];
  let remainingText = text.trim();

  // 1. Extract effort hours
  let effortHours = null;
  const effortMatch = remainingText.match(EFFORT_REGEX);
  if (effortMatch) {
    effortHours = parseFloat(effortMatch[1]);
    remainingText = remainingText.replace(effortMatch[0], ' ');
  }

  // 2. Detect ambiguous numeric dates (e.g. 05/11 vs 11/05 where both numbers <= 12)
  const ambMatch = text.match(AMBIGUOUS_DATE_REGEX);
  if (ambMatch) {
    const num1 = parseInt(ambMatch[1], 10);
    const num2 = parseInt(ambMatch[2], 10);
    if (num1 <= 12 && num2 <= 12 && num1 !== num2) {
      warnings.push(`Ambiguous date format detected; interpreted day-first (${num1}/${num2} as Day ${num1}).`);
    }
  }

  // 3. Parse date and time with day-first convention in target IANA timezone
  const referenceDate = options.referenceDate || new Date();
  const timeZone = options.timezone || null;

  let chronoReference = referenceDate;
  if (timeZone) {
    const refParts = getZonedWallClockParts(referenceDate, timeZone);
    chronoReference = new Date(
      refParts.year,
      refParts.month - 1,
      refParts.day,
      refParts.hour,
      refParts.minute,
      refParts.second
    );
  }

  const parsedResults = chrono.en.GB.parse(remainingText, chronoReference);

  let dueAt = null;
  let hasDueTime = false;

  if (parsedResults.length > 0) {
    const parsed = parsedResults[0];
    const isHourCertain = parsed.start.isCertain('hour');

    if (timeZone) {
      const year = parsed.start.get('year');
      const month = parsed.start.get('month');
      const day = parsed.start.get('day');
      const hour = isHourCertain ? parsed.start.get('hour') : 23;
      const minute = isHourCertain ? parsed.start.get('minute') : 59;
      const second = isHourCertain ? (parsed.start.get('second') || 0) : 0;

      dueAt = zonedWallClockToUtc({ year, month, day, hour, minute, second }, timeZone).toISOString();
      hasDueTime = isHourCertain;

      if (!isHourCertain) {
        warnings.push(
          'No time specified — defaulted to end of day (11:59 PM). Reminders will be scheduled for 10:30 PM the night before and 7:00 AM the morning of.'
        );
      }
    } else if (isHourCertain) {
      dueAt = parsed.start.date().toISOString();
      hasDueTime = true;
    } else {
      const dateOnly = parsed.start.date();
      dateOnly.setHours(23, 59, 0, 0);
      dueAt = dateOnly.toISOString();
      hasDueTime = false;
      warnings.push(
        'No time specified — defaulted to end of day (11:59 PM). Reminders will be scheduled for 10:30 PM the night before and 7:00 AM the morning of.'
      );
    }

    // Remove the parsed date text from the title
    remainingText =
      remainingText.slice(0, parsed.index) +
      ' ' +
      remainingText.slice(parsed.index + parsed.text.length);
  } else {
    warnings.push('No due date detected. Add a due date to enable reminders and slack ranking.');
  }

  // 4. Extract subject heuristic
  let subject = null;
  const subjectMatch = text.match(KNOWN_SUBJECTS_REGEX);
  if (subjectMatch) {
    subject = subjectMatch[1].toUpperCase();
  }

  // 5. Clean up title
  let title = remainingText
    .replace(/\b(by|due|on|at|before|in|for)\s*$/i, '')
    .replace(/^\s*(by|due|on|at|before|in|for)\s*/i, '')
    .replace(/\s+/g, ' ')
    .trim();

  title = title.replace(/[,\-:;]+$/, '').trim();

  if (!title) {
    title = text.trim();
  }

  return {
    title,
    subject,
    dueAt,
    hasDueTime,
    effortHours,
    warnings,
  };
}

module.exports = {
  parseDeadlineText,
  getZonedWallClockParts,
  zonedWallClockToUtc,
};
