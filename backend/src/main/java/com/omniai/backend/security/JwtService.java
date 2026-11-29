package com.omniai.backend.security;

import com.omniai.backend.entity.User;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.io.Decoders;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.Arrays;
import java.util.Date;

@Service
public class JwtService {
    private static final Duration TOKEN_LIFETIME = Duration.ofHours(8);

    private final SecretKey signingKey;

    public JwtService(@Value("${app.jwt.secret:}") String configuredSecret) {
        byte[] keyBytes;
        if (configuredSecret == null || configuredSecret.isBlank()) {
            keyBytes = new byte[32];
            new SecureRandom().nextBytes(keyBytes);
        } else {
            try {
                keyBytes = Decoders.BASE64.decode(configuredSecret);
            } catch (IllegalArgumentException exception) {
                throw new IllegalStateException("JWT_SECRET must be a Base64-encoded key.", exception);
            }
            if (keyBytes.length < 32) {
                Arrays.fill(keyBytes, (byte) 0);
                throw new IllegalStateException("JWT_SECRET must decode to at least 32 bytes.");
            }
        }
        signingKey = Keys.hmacShaKeyFor(keyBytes);
        Arrays.fill(keyBytes, (byte) 0);
    }

    public String issueToken(User user) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(user.getEmail())
                .claim("role", user.getRole().name())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(TOKEN_LIFETIME)))
                .signWith(signingKey)
                .compact();
    }

    public Claims parse(String token) {
        return Jwts.parser()
                .verifyWith(signingKey)
                .build()
                .parseSignedClaims(token)
                .getPayload();
    }
}
