import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../data/password_recovery_repository.dart';
import 'auth_controller.dart';

/// Default 60-second resend cooldown matching the M3.5.2 backend policy.
/// Overridable in tests for deterministic countdown verification.
final recoveryResendCooldownSecondsProvider = Provider<int>((ref) => 60);

/// Tick interval for the resend cooldown timer (1 second in production).
/// Overridable in tests to avoid waiting 60 real seconds.
final recoveryCooldownTickProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 1),
);

/// Shared provider for Kheyal's dedicated password recovery repository.
final passwordRecoveryRepositoryProvider = Provider<PasswordRecoveryRepository>(
  (ref) {
    final dio = ref.watch(dioProvider);
    return DioPasswordRecoveryRepository(dio: dio);
  },
);

/// Immutable in-memory state for the 3-step password recovery flow.
///
/// Sensitive values ([resetToken]) are never persisted to disk or logged.
@immutable
class PasswordRecoveryState {
  const PasswordRecoveryState({
    this.email,
    this.resetToken,
    this.resetTokenExpiresAt,
    this.isSubmitting = false,
    this.infoMessage,
    this.errorMessage,
    this.fieldErrors = const {},
    this.resendCooldownSeconds = 0,
  });

  final String? email;
  final String? resetToken;
  final DateTime? resetTokenExpiresAt;
  final bool isSubmitting;
  final String? infoMessage;
  final String? errorMessage;
  final Map<String, String> fieldErrors;
  final int resendCooldownSeconds;

  bool get hasEmail => email != null && email!.isNotEmpty;
  bool get hasResetToken => resetToken != null && resetToken!.isNotEmpty;
  bool get canResend => hasEmail && !isSubmitting && resendCooldownSeconds == 0;

  PasswordRecoveryState copyWith({
    String? email,
    bool clearEmail = false,
    String? resetToken,
    bool clearResetToken = false,
    DateTime? resetTokenExpiresAt,
    bool clearResetTokenExpiresAt = false,
    bool? isSubmitting,
    String? infoMessage,
    bool clearInfoMessage = false,
    String? errorMessage,
    bool clearError = false,
    Map<String, String>? fieldErrors,
    int? resendCooldownSeconds,
  }) {
    return PasswordRecoveryState(
      email: clearEmail ? null : (email ?? this.email),
      resetToken: clearResetToken ? null : (resetToken ?? this.resetToken),
      resetTokenExpiresAt: clearResetTokenExpiresAt
          ? null
          : (resetTokenExpiresAt ?? this.resetTokenExpiresAt),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      infoMessage:
          clearInfoMessage ? null : (infoMessage ?? this.infoMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      fieldErrors: clearError ? const {} : (fieldErrors ?? this.fieldErrors),
      resendCooldownSeconds:
          resendCooldownSeconds ?? this.resendCooldownSeconds,
    );
  }
}

final passwordRecoveryControllerProvider =
    NotifierProvider<PasswordRecoveryController, PasswordRecoveryState>(
  PasswordRecoveryController.new,
);

class PasswordRecoveryController extends Notifier<PasswordRecoveryState> {
  Timer? _cooldownTimer;
  bool _disposed = false;
  int _flowGeneration = 0;

  @override
  PasswordRecoveryState build() {
    _disposed = false;
    _cancelCooldownTimer();
    ref.onDispose(() {
      _disposed = true;
      _cancelCooldownTimer();
    });
    return const PasswordRecoveryState();
  }

  PasswordRecoveryRepository get _repository =>
      ref.read(passwordRecoveryRepositoryProvider);

  void _cancelCooldownTimer() {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
  }

  void _startCooldown() {
    _cancelCooldownTimer();
    final totalSeconds = ref.read(recoveryResendCooldownSecondsProvider);
    final safeTotal = totalSeconds < 0 ? 0 : totalSeconds;

    state = state.copyWith(resendCooldownSeconds: safeTotal);
    if (safeTotal == 0) {
      return;
    }

    final tick = ref.read(recoveryCooldownTickProvider);
    _cooldownTimer = Timer.periodic(tick, (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      final next = state.resendCooldownSeconds - 1;
      if (next <= 0) {
        timer.cancel();
        _cooldownTimer = null;
        state = state.copyWith(resendCooldownSeconds: 0);
      } else {
        state = state.copyWith(resendCooldownSeconds: next);
      }
    });
  }

  /// Step 1: Request a 6-digit recovery OTP for [email].
  /// Clears any stale reset token and previous recovery state before issuing.
  Future<bool> requestOtp(String email) async {
    if (state.isSubmitting) {
      return false;
    }

    final normalizedEmail = email.trim().toLowerCase();
    final generation = ++_flowGeneration;
    _cancelCooldownTimer();

    state = const PasswordRecoveryState(isSubmitting: true);

    try {
      final message = await _repository.requestPasswordReset(
        email: normalizedEmail,
      );
      if (_disposed || generation != _flowGeneration) {
        return false;
      }

      state = PasswordRecoveryState(
        email: normalizedEmail,
        isSubmitting: false,
        infoMessage: message,
      );
      _startCooldown();
      return true;
    } on ApiException catch (err) {
      if (_disposed || generation != _flowGeneration) {
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
      if (_disposed || generation != _flowGeneration) {
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Unable to send recovery code right now. Please try again.',
      );
      return false;
    }
  }

  /// Step 2 (resend): Re-request a 6-digit recovery OTP once cooldown reaches 0.
  Future<bool> resendOtp() async {
    if (!state.canResend) {
      return false;
    }

    final targetEmail = state.email!;
    final generation = _flowGeneration;
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
    );

    try {
      final message = await _repository.requestPasswordReset(
        email: targetEmail,
      );
      if (_disposed || generation != _flowGeneration) {
        return false;
      }

      state = state.copyWith(
        isSubmitting: false,
        infoMessage: message,
        clearError: true,
        clearResetToken: true,
        clearResetTokenExpiresAt: true,
      );
      _startCooldown();
      return true;
    } on ApiException catch (err) {
      if (_disposed || generation != _flowGeneration) {
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
      if (_disposed || generation != _flowGeneration) {
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Unable to resend recovery code right now. Please try again.',
      );
      return false;
    }
  }

  /// Step 2 (verify): Verify the 6-digit OTP and store the returned reset token
  /// strictly in memory.
  Future<bool> verifyOtp(String otp) async {
    if (state.isSubmitting || !state.hasEmail) {
      return false;
    }

    final targetEmail = state.email!;
    final generation = _flowGeneration;
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
    );

    try {
      final result = await _repository.verifyResetOtp(
        email: targetEmail,
        otp: otp.trim(),
      );
      if (_disposed || generation != _flowGeneration) {
        return false;
      }

      state = state.copyWith(
        isSubmitting: false,
        resetToken: result.resetToken,
        resetTokenExpiresAt: result.expiresAt,
        clearError: true,
      );
      return true;
    } on ApiException catch (err) {
      if (_disposed || generation != _flowGeneration) {
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return false;
    } catch (_) {
      if (_disposed || generation != _flowGeneration) {
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Unable to verify code right now. Please try again.',
      );
      return false;
    }
  }

  /// Step 3: Submit the new password with the in-memory single-use reset token.
  /// Clears all sensitive recovery state immediately upon success.
  Future<String?> submitNewPassword(String password) async {
    if (state.isSubmitting || !state.hasResetToken) {
      return null;
    }

    final token = state.resetToken!;
    final generation = _flowGeneration;
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
    );

    try {
      final message = await _repository.resetPassword(
        resetToken: token,
        password: password,
      );
      if (_disposed || generation != _flowGeneration) {
        return null;
      }

      // Immediately purge sensitive recovery state (resetToken, email, expiry)
      _flowGeneration++;
      _cancelCooldownTimer();
      state = const PasswordRecoveryState();
      return message;
    } on ApiException catch (err) {
      if (_disposed || generation != _flowGeneration) {
        return null;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: err.message,
        fieldErrors: err.fieldErrors,
      );
      return null;
    } catch (_) {
      if (_disposed || generation != _flowGeneration) {
        return null;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Unable to update password right now. Please try again.',
      );
      return null;
    }
  }

  /// Invalidates only the in-memory reset token when the user backs out of
  /// Step 3 to Step 2, forcing fresh OTP verification before resetting.
  void invalidateResetToken() {
    if (_disposed) return;
    state = state.copyWith(
      clearResetToken: true,
      clearResetTokenExpiresAt: true,
      clearError: true,
    );
  }

  /// Clears active error and field-level validation messages.
  void clearError() {
    if (_disposed) return;
    if (state.errorMessage != null || state.fieldErrors.isNotEmpty) {
      state = state.copyWith(clearError: true);
    }
  }

  /// Resets the entire password recovery flow and cancels any active timer.
  void resetFlow() {
    if (_disposed) return;
    _flowGeneration++;
    _cancelCooldownTimer();
    state = const PasswordRecoveryState();
  }
}
