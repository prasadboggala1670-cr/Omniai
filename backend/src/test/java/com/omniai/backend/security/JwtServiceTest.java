package com.omniai.backend.security;

import com.omniai.backend.entity.User;
import com.omniai.backend.enums.Role;
import io.jsonwebtoken.Claims;
import org.junit.jupiter.api.Test;

import java.security.SecureRandom;
import java.util.Base64;

import static org.junit.jupiter.api.Assertions.assertEquals;

class JwtServiceTest {
    @Test
    void issuesAndParsesSignedTokenWithoutEmbeddingAStaticKey() {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        JwtService jwtService = new JwtService(Base64.getEncoder().encodeToString(key));

        User user = new User();
        user.setEmail("villager@example.test");
        user.setRole(Role.VILLAGER);
        String token = jwtService.issueToken(user);
        Claims claims = jwtService.parse(token);

        assertEquals(user.getEmail(), claims.getSubject());
        assertEquals(Role.VILLAGER.name(), claims.get("role", String.class));
    }
}
