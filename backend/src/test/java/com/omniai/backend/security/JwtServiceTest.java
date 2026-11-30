package com.omniai.backend.security;

import com.omniai.backend.entity.User;
import com.omniai.backend.enums.Role;
import io.jsonwebtoken.Claims;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;
import java.security.SecureRandom;
import java.util.Base64;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class JwtServiceTest {
    @TempDir
    Path temporaryDirectory;

    @Test
    void configuredEnvironmentKeySignsAndParsesToken() {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        Path unusedFile = temporaryDirectory.resolve("not-created.key");
        JwtService jwtService = new JwtService(Base64.getEncoder().encodeToString(key), unusedFile.toString());

        User user = new User();
        user.setEmail("villager@example.test");
        user.setRole(Role.VILLAGER);
        String token = jwtService.issueToken(user);
        Claims claims = jwtService.parse(token);

        assertEquals(user.getEmail(), claims.getSubject());
        assertEquals(Role.VILLAGER.name(), claims.get("role", String.class));
        assertEquals(0, claims.get("ver", Integer.class));
        assertFalse(java.nio.file.Files.exists(unusedFile));
    }

    @Test
    void generatedKeyIsPersistedAndCanVerifyTokensAfterServiceRecreation() {
        Path keyFile = temporaryDirectory.resolve(".local").resolve("jwt-secret.key");
        JwtService firstService = new JwtService("", keyFile.toString());

        User user = new User();
        user.setEmail("villager@example.test");
        user.setRole(Role.VILLAGER);
        String token = firstService.issueToken(user);

        JwtService restartedService = new JwtService("", keyFile.toString());
        Claims claims = restartedService.parse(token);

        assertEquals(user.getEmail(), claims.getSubject());
        assertEquals(Role.VILLAGER.name(), claims.get("role", String.class));
        assertEquals(0, claims.get("ver", Integer.class));
        assertTrue(java.nio.file.Files.exists(keyFile));
    }
}
