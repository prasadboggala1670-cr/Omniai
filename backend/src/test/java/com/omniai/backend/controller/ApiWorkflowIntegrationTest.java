package com.omniai.backend.controller;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

import java.security.SecureRandom;
import java.util.Base64;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles({"dev", "h2"})
class ApiWorkflowIntegrationTest {
    private static final String ADMIN_EMAIL = "admin-" + UUID.randomUUID() + "@example.test";
    private static final String ADMIN_PASSWORD = randomPassword();

    @Autowired
    private TestRestTemplate restTemplate;

    @DynamicPropertySource
    static void adminBootstrapProperties(DynamicPropertyRegistry registry) {
        registry.add("OMNIAI_ADMIN_EMAIL", () -> ADMIN_EMAIL);
        registry.add("OMNIAI_ADMIN_PASSWORD", () -> ADMIN_PASSWORD);
    }

    @Test
    void villagerComplaintFlowAndAdminAuthorizationWork() {
        String villagerEmail = "villager-" + UUID.randomUUID() + "@example.test";
        String villagerPassword = randomPassword();
        ResponseEntity<Map> registration = restTemplate.postForEntity(
                "/api/auth/register",
                Map.of("name", "Demo Villager", "email", villagerEmail, "password", villagerPassword),
                Map.class
        );
        assertEquals(HttpStatus.CREATED, registration.getStatusCode());

        String villagerToken = login(villagerEmail, villagerPassword);
        HttpHeaders villagerHeaders = bearerHeaders(villagerToken);
        ResponseEntity<Map> submission = restTemplate.exchange(
                "/api/complaints",
                HttpMethod.POST,
                new HttpEntity<>(Map.of(
                        "title", "Water pipe leak",
                        "description", "A water pipe has been leaking near the village school."
                ), villagerHeaders),
                Map.class
        );
        assertEquals(HttpStatus.CREATED, submission.getStatusCode());
        Long complaintId = ((Number) submission.getBody().get("id")).longValue();

        ResponseEntity<String> myComplaints = restTemplate.exchange(
                "/api/complaints/my",
                HttpMethod.GET,
                new HttpEntity<>(villagerHeaders),
                String.class
        );
        assertEquals(HttpStatus.OK, myComplaints.getStatusCode());
        assertNotNull(myComplaints.getBody());

        String adminToken = login(ADMIN_EMAIL, ADMIN_PASSWORD);
        ResponseEntity<Map> updated = restTemplate.exchange(
                "/api/admin/complaints/" + complaintId + "/status",
                HttpMethod.PATCH,
                new HttpEntity<>(Map.of("status", "ASSIGNED", "note", "Assigned to water team."),
                        bearerHeaders(adminToken)),
                Map.class
        );
        assertEquals(HttpStatus.OK, updated.getStatusCode());
        assertEquals("ASSIGNED", updated.getBody().get("status"));

        ResponseEntity<String> forbidden = restTemplate.exchange(
                "/api/admin/stats",
                HttpMethod.GET,
                new HttpEntity<>(villagerHeaders),
                String.class
        );
        assertEquals(HttpStatus.FORBIDDEN, forbidden.getStatusCode());
    }

    private String login(String email, String password) {
        ResponseEntity<Map> response = restTemplate.postForEntity(
                "/api/auth/login",
                Map.of("email", email, "password", password),
                Map.class
        );
        assertEquals(HttpStatus.OK, response.getStatusCode());
        return (String) response.getBody().get("token");
    }

    private HttpHeaders bearerHeaders(String token) {
        HttpHeaders headers = new HttpHeaders();
        headers.setBearerAuth(token);
        return headers;
    }

    private static String randomPassword() {
        byte[] random = new byte[32];
        new SecureRandom().nextBytes(random);
        String password = Base64.getUrlEncoder().withoutPadding().encodeToString(random);
        java.util.Arrays.fill(random, (byte) 0);
        return password;
    }
}
