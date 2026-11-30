package com.omniai.backend.controller;

import com.omniai.backend.dto.AuthResponse;
import com.omniai.backend.dto.UserResponse;
import com.omniai.backend.entity.PasswordReset;
import com.omniai.backend.entity.User;
import com.omniai.backend.repository.PasswordResetRepository;
import com.omniai.backend.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import java.util.Map;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles({"dev", "h2"})
class PasswordResetIntegrationTest {
    private static final String OLD_PASSWORD = "OldStrongPass1!";
    private static final String NEW_PASSWORD = "NewStrongPass2!";

    @Autowired
    private TestRestTemplate restTemplate;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private PasswordResetRepository passwordResetRepository;

    @MockitoBean
    private JavaMailSender mailSender;

    @BeforeEach
    void resetMailMock() {
        reset(mailSender);
    }

    @Test
    void verifiedResetChangesPasswordAndInvalidatesExistingJwt() {
        String email = "reset-" + UUID.randomUUID() + "@example.test";
        register(email, OLD_PASSWORD);
        String oldJwt = login(email, OLD_PASSWORD).getBody().token();

        ResponseEntity<Map> requested = requestOtp(email);
        assertEquals(HttpStatus.ACCEPTED, requested.getStatusCode());
        assertFalse(requested.getBody().toString().matches(".*\\b\\d{6}\\b.*"));

        SimpleMailMessage emailMessage = captureSentMessage();
        assertEquals(email, emailMessage.getTo()[0]);
        String otp = extractOtp(emailMessage.getText());
        User user = userRepository.findByEmailIgnoreCase(email).orElseThrow();
        PasswordReset storedOtp = passwordResetRepository
                .findTopByUser_IdOrderByCreatedAtDesc(user.getId())
                .orElseThrow();
        assertFalse(storedOtp.getOtpHash().equals(otp));

        ResponseEntity<Map> cooldown = restTemplate.postForEntity(
                "/api/auth/password-reset/resend",
                Map.of("email", email),
                Map.class
        );
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, cooldown.getStatusCode());

        String wrongOtp = otp.equals("000000") ? "000001" : "000000";
        ResponseEntity<String> invalidCode = restTemplate.postForEntity(
                "/api/auth/password-reset/verify",
                Map.of("email", email, "otp", wrongOtp),
                String.class
        );
        assertEquals(HttpStatus.BAD_REQUEST, invalidCode.getStatusCode());

        ResponseEntity<Map> verified = restTemplate.postForEntity(
                "/api/auth/password-reset/verify",
                Map.of("email", email, "otp", otp),
                Map.class
        );
        assertEquals(HttpStatus.OK, verified.getStatusCode());
        assertFalse(verified.getBody().toString().contains(otp));
        String resetToken = (String) verified.getBody().get("resetToken");
        assertNotNull(resetToken);

        ResponseEntity<Void> mismatch = restTemplate.postForEntity(
                "/api/auth/password-reset/complete",
                Map.of(
                        "resetToken", resetToken,
                        "newPassword", NEW_PASSWORD,
                        "confirmPassword", OLD_PASSWORD
                ),
                Void.class
        );
        assertEquals(HttpStatus.BAD_REQUEST, mismatch.getStatusCode());

        ResponseEntity<Void> completed = restTemplate.postForEntity(
                "/api/auth/password-reset/complete",
                Map.of(
                        "resetToken", resetToken,
                        "newPassword", NEW_PASSWORD,
                        "confirmPassword", NEW_PASSWORD
                ),
                Void.class
        );
        assertEquals(HttpStatus.NO_CONTENT, completed.getStatusCode());
        assertEquals(HttpStatus.UNAUTHORIZED, login(email, OLD_PASSWORD).getStatusCode());
        assertEquals(HttpStatus.OK, login(email, NEW_PASSWORD).getStatusCode());

        HttpHeaders oldHeaders = new HttpHeaders();
        oldHeaders.setBearerAuth(oldJwt);
        ResponseEntity<String> revokedSession = restTemplate.exchange(
                "/api/complaints/my",
                HttpMethod.GET,
                new HttpEntity<>(oldHeaders),
                String.class
        );
        assertEquals(HttpStatus.UNAUTHORIZED, revokedSession.getStatusCode());
    }

    @Test
    void unknownEmailReceivesSameAcceptedResponseWithoutSendingMail() {
        ResponseEntity<Map> response = requestOtp("missing-" + UUID.randomUUID() + "@example.test");

        assertEquals(HttpStatus.ACCEPTED, response.getStatusCode());
        assertEquals(
                "If an account exists for that email, a verification code has been sent.",
                response.getBody().get("message")
        );
        verify(mailSender, never()).send(any(SimpleMailMessage.class));
    }

    @Test
    void smtpFailureReturnsAnExplicitGenericError() {
        String email = "smtp-" + UUID.randomUUID() + "@example.test";
        register(email, OLD_PASSWORD);
        doThrow(new MailSendException("test mail transport failure"))
                .when(mailSender).send(any(SimpleMailMessage.class));

        ResponseEntity<Map> response = requestOtp(email);

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, response.getStatusCode());
        assertFalse(response.getBody().toString().matches(".*\\b\\d{6}\\b.*"));
    }

    @Test
    void fifthIncorrectOtpAttemptInvalidatesTheCode() {
        String email = "locked-" + UUID.randomUUID() + "@example.test";
        register(email, OLD_PASSWORD);
        assertEquals(HttpStatus.ACCEPTED, requestOtp(email).getStatusCode());
        String otp = extractOtp(captureSentMessage().getText());
        String wrongOtp = otp.equals("999999") ? "999998" : "999999";

        for (int attempt = 0; attempt < 5; attempt++) {
            ResponseEntity<String> response = restTemplate.postForEntity(
                    "/api/auth/password-reset/verify",
                    Map.of("email", email, "otp", wrongOtp),
                    String.class
            );
            assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
        }

        ResponseEntity<String> blocked = restTemplate.postForEntity(
                "/api/auth/password-reset/verify",
                Map.of("email", email, "otp", otp),
                String.class
        );
        assertEquals(HttpStatus.BAD_REQUEST, blocked.getStatusCode());
    }

    @Test
    void expiredOtpCannotBeVerified() {
        String email = "expired-" + UUID.randomUUID() + "@example.test";
        register(email, OLD_PASSWORD);
        assertEquals(HttpStatus.ACCEPTED, requestOtp(email).getStatusCode());
        String otp = extractOtp(captureSentMessage().getText());
        User user = userRepository.findByEmailIgnoreCase(email).orElseThrow();
        PasswordReset reset = passwordResetRepository
                .findTopByUser_IdOrderByCreatedAtDesc(user.getId())
                .orElseThrow();
        reset.setExpiryTime(java.time.Instant.now().minusSeconds(1));
        passwordResetRepository.saveAndFlush(reset);

        ResponseEntity<String> expired = restTemplate.postForEntity(
                "/api/auth/password-reset/verify",
                Map.of("email", email, "otp", otp),
                String.class
        );

        assertEquals(HttpStatus.BAD_REQUEST, expired.getStatusCode());
    }

    private void register(String email, String password) {
        ResponseEntity<UserResponse> response = restTemplate.postForEntity(
                "/api/auth/register",
                Map.of("name", "Reset Test", "email", email, "password", password),
                UserResponse.class
        );
        assertEquals(HttpStatus.CREATED, response.getStatusCode());
    }

    private ResponseEntity<AuthResponse> login(String email, String password) {
        return restTemplate.postForEntity(
                "/api/auth/login",
                Map.of("email", email, "password", password),
                AuthResponse.class
        );
    }

    private ResponseEntity<Map> requestOtp(String email) {
        return restTemplate.postForEntity(
                "/api/auth/password-reset/request",
                Map.of("email", email),
                Map.class
        );
    }

    private SimpleMailMessage captureSentMessage() {
        var captor = org.mockito.ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mailSender).send(captor.capture());
        return captor.getValue();
    }

    private String extractOtp(String emailText) {
        Matcher matcher = Pattern.compile("\\b(\\d{6})\\b").matcher(emailText);
        assertTrue(matcher.find());
        return matcher.group(1);
    }
}
