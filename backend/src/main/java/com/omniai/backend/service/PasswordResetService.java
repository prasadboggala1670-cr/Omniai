package com.omniai.backend.service;

import com.omniai.backend.dto.PasswordResetCompleteRequest;
import com.omniai.backend.entity.PasswordReset;
import com.omniai.backend.entity.User;
import com.omniai.backend.repository.PasswordResetRepository;
import com.omniai.backend.repository.UserRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.mail.MailException;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.Arrays;
import java.util.Base64;
import java.util.Locale;
import java.util.Optional;

@Service
public class PasswordResetService {
    private static final Duration OTP_LIFETIME = Duration.ofMinutes(5);
    private static final Duration RESET_TOKEN_LIFETIME = Duration.ofMinutes(5);
    private static final Duration RESEND_COOLDOWN = Duration.ofSeconds(60);
    private static final Duration SEND_WINDOW = Duration.ofHours(1);
    private static final int MAX_SENDS_PER_WINDOW = 5;
    private static final int MAX_OTP_ATTEMPTS = 5;

    private final UserRepository userRepository;
    private final PasswordResetRepository passwordResetRepository;
    private final PasswordEncoder passwordEncoder;
    private final JavaMailSender mailSender;
    private final SecureRandom secureRandom = new SecureRandom();
    private final String senderAddress;

    public PasswordResetService(
            UserRepository userRepository,
            PasswordResetRepository passwordResetRepository,
            PasswordEncoder passwordEncoder,
            JavaMailSender mailSender,
            @Value("${app.mail.from:no-reply@omniai.local}") String senderAddress
    ) {
        this.userRepository = userRepository;
        this.passwordResetRepository = passwordResetRepository;
        this.passwordEncoder = passwordEncoder;
        this.mailSender = mailSender;
        this.senderAddress = senderAddress;
    }

    @Transactional
    public void requestOtp(String email) {
        issueOtp(email, false);
    }

    @Transactional
    public void resendOtp(String email) {
        issueOtp(email, true);
    }

    private void issueOtp(String email, boolean resend) {
        Optional<User> userResult = userRepository.findByEmailIgnoreCase(normalizeEmail(email));
        if (userResult.isEmpty()) {
            return;
        }

        User user = userResult.get();
        Instant now = Instant.now();
        Optional<PasswordReset> latestResult = passwordResetRepository
                .findTopByUser_IdOrderByCreatedAtDesc(user.getId());

        if (resend && latestResult.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "There is no active code to resend.");
        }
        if (latestResult.isPresent()) {
            PasswordReset latest = latestResult.get();
            if (resend && (latest.isInvalidated() || latest.isVerified()
                    || !latest.getExpiryTime().isAfter(now))) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "There is no active code to resend.");
            }
            if (latest.getCreatedAt().plus(RESEND_COOLDOWN).isAfter(now)) {
                throw new ResponseStatusException(
                        HttpStatus.TOO_MANY_REQUESTS,
                        "Wait 60 seconds before requesting another code."
                );
            }
        }
        if (passwordResetRepository.countByUser_IdAndCreatedAtAfter(user.getId(), now.minus(SEND_WINDOW))
                >= MAX_SENDS_PER_WINDOW) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS,
                    "Too many verification emails were requested. Try again later."
            );
        }

        passwordResetRepository.findByUser_IdAndInvalidatedFalse(user.getId())
                .forEach(reset -> reset.setInvalidated(true));

        String otp = String.format(Locale.ROOT, "%06d", secureRandom.nextInt(1_000_000));
        PasswordReset reset = new PasswordReset();
        reset.setUser(user);
        reset.setOtpHash(passwordEncoder.encode(otp));
        reset.setExpiryTime(now.plus(OTP_LIFETIME));
        passwordResetRepository.save(reset);

        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(senderAddress);
        message.setTo(user.getEmail());
        message.setSubject("Omniai password reset code");
        message.setText("Your Omniai password reset code is " + otp
                + ". It expires in 5 minutes. If you did not request this, ignore this email.");
        try {
            mailSender.send(message);
        } catch (MailException exception) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE,
                    "The verification email could not be sent. Please try again later."
            );
        }
    }

    @Transactional
    public Optional<String> verifyOtp(String email, String otp) {
        Optional<User> userResult = userRepository.findByEmailIgnoreCase(normalizeEmail(email));
        if (userResult.isEmpty()) {
            return Optional.empty();
        }

        Instant now = Instant.now();
        Optional<PasswordReset> resetResult = passwordResetRepository
                .findTopByUser_IdOrderByCreatedAtDesc(userResult.get().getId());
        if (resetResult.isEmpty()) {
            return Optional.empty();
        }

        PasswordReset reset = resetResult.get();
        if (reset.isInvalidated() || reset.isVerified() || !reset.getExpiryTime().isAfter(now)
                || reset.getAttempts() >= MAX_OTP_ATTEMPTS) {
            reset.setInvalidated(true);
            return Optional.empty();
        }
        if (!passwordEncoder.matches(otp, reset.getOtpHash())) {
            int attempts = reset.getAttempts() + 1;
            reset.setAttempts(attempts);
            if (attempts >= MAX_OTP_ATTEMPTS) {
                reset.setInvalidated(true);
            }
            return Optional.empty();
        }

        String resetToken = createResetToken();
        reset.setVerified(true);
        reset.setResetTokenHash(sha256(resetToken));
        reset.setResetTokenExpiryTime(now.plus(RESET_TOKEN_LIFETIME));
        return Optional.of(resetToken);
    }

    @Transactional
    public boolean completeReset(PasswordResetCompleteRequest request) {
        if (!request.newPassword().equals(request.confirmPassword())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "The new passwords do not match.");
        }

        String resetTokenHash = sha256(request.resetToken());
        Optional<PasswordReset> resetResult = passwordResetRepository
                .findTopByResetTokenHashAndVerifiedTrueAndInvalidatedFalseOrderByCreatedAtDesc(resetTokenHash);
        if (resetResult.isEmpty()) {
            return false;
        }

        PasswordReset reset = resetResult.get();
        Instant now = Instant.now();
        if (reset.getResetTokenExpiryTime() == null
                || !reset.getResetTokenExpiryTime().isAfter(now)
                || !constantTimeEquals(reset.getResetTokenHash(), resetTokenHash)) {
            return false;
        }

        User user = reset.getUser();
        user.setPasswordHash(passwordEncoder.encode(request.newPassword()));
        user.setTokenVersion(user.getTokenVersion() + 1);
        userRepository.save(user);
        passwordResetRepository.findByUser_IdAndInvalidatedFalse(user.getId())
                .forEach(activeReset -> activeReset.setInvalidated(true));
        return true;
    }

    private String createResetToken() {
        byte[] tokenBytes = new byte[32];
        secureRandom.nextBytes(tokenBytes);
        try {
            return Base64.getUrlEncoder().withoutPadding().encodeToString(tokenBytes);
        } finally {
            Arrays.fill(tokenBytes, (byte) 0);
        }
    }

    private String sha256(String value) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.UTF_8));
            try {
                return java.util.HexFormat.of().formatHex(digest);
            } finally {
                Arrays.fill(digest, (byte) 0);
            }
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException("SHA-256 is unavailable.", exception);
        }
    }

    private boolean constantTimeEquals(String storedHash, String candidateHash) {
        return storedHash != null && MessageDigest.isEqual(
                storedHash.getBytes(StandardCharsets.US_ASCII),
                candidateHash.getBytes(StandardCharsets.US_ASCII)
        );
    }

    private String normalizeEmail(String email) {
        return email.trim().toLowerCase(Locale.ROOT);
    }
}
