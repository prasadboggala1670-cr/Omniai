package com.omniai.backend.controller;

import com.omniai.backend.dto.AuthResponse;
import com.omniai.backend.dto.LoginRequest;
import com.omniai.backend.dto.OtpVerificationRequest;
import com.omniai.backend.dto.PasswordResetCompleteRequest;
import com.omniai.backend.dto.PasswordResetMessage;
import com.omniai.backend.dto.PasswordResetRequest;
import com.omniai.backend.dto.RegisterRequest;
import com.omniai.backend.dto.ResetTokenResponse;
import com.omniai.backend.dto.UserResponse;
import com.omniai.backend.service.AuthService;
import com.omniai.backend.service.PasswordResetService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final AuthService authService;
    private final PasswordResetService passwordResetService;

    public AuthController(AuthService authService, PasswordResetService passwordResetService) {
        this.authService = authService;
        this.passwordResetService = passwordResetService;
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public UserResponse register(@Valid @RequestBody RegisterRequest request) {
        return authService.register(request);
    }

    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody LoginRequest request) {
        return authService.login(request);
    }

    @PostMapping("/password-reset/request")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public PasswordResetMessage requestPasswordReset(@Valid @RequestBody PasswordResetRequest request) {
        passwordResetService.requestOtp(request.email());
        return genericResetMessage();
    }

    @PostMapping("/password-reset/resend")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public PasswordResetMessage resendPasswordReset(@Valid @RequestBody PasswordResetRequest request) {
        passwordResetService.resendOtp(request.email());
        return genericResetMessage();
    }

    @PostMapping("/password-reset/verify")
    public ResetTokenResponse verifyPasswordReset(@Valid @RequestBody OtpVerificationRequest request) {
        String resetToken = passwordResetService.verifyOtp(request.email(), request.otp())
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "The code is invalid or expired. Request a new code and try again."
                ));
        return new ResetTokenResponse(resetToken);
    }

    @PostMapping("/password-reset/complete")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void completePasswordReset(@Valid @RequestBody PasswordResetCompleteRequest request) {
        if (!passwordResetService.completeReset(request)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "The reset session is invalid or expired. Request a new code and try again."
            );
        }
    }

    private PasswordResetMessage genericResetMessage() {
        return new PasswordResetMessage(
                "If an account exists for that email, a verification code has been sent."
        );
    }
}
