package com.omniai.backend.security;

import com.omniai.backend.entity.User;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.io.Decoders;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.FileAlreadyExistsException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.Arrays;
import java.util.Date;
import java.util.EnumSet;
import java.util.List;
import java.nio.file.attribute.AclEntry;
import java.nio.file.attribute.AclEntryPermission;
import java.nio.file.attribute.AclEntryType;
import java.nio.file.attribute.AclFileAttributeView;
import java.nio.file.attribute.PosixFilePermission;
import java.nio.file.attribute.UserPrincipal;

@Service
public class JwtService {
    private static final Duration TOKEN_LIFETIME = Duration.ofHours(8);

    private final SecretKey signingKey;

    public JwtService(
            @Value("${app.jwt.secret:}") String configuredSecret,
            @Value("${app.jwt.secret-file:.local/jwt-secret.key}") String secretFile
    ) {
        byte[] keyBytes = configuredSecret == null || configuredSecret.isBlank()
                ? loadOrCreateKey(Path.of(secretFile))
                : decodeConfiguredKey(configuredSecret);
        try {
            signingKey = Keys.hmacShaKeyFor(keyBytes);
        } finally {
            Arrays.fill(keyBytes, (byte) 0);
        }
    }

    private static byte[] decodeConfiguredKey(String configuredSecret) {
        byte[] keyBytes;
        try {
            keyBytes = Decoders.BASE64.decode(configuredSecret);
        } catch (IllegalArgumentException exception) {
            throw new IllegalStateException("JWT_SECRET must be a Base64-encoded key.", exception);
        }
        if (keyBytes.length < 32) {
            Arrays.fill(keyBytes, (byte) 0);
            throw new IllegalStateException("JWT_SECRET must decode to at least 32 bytes.");
        }
        return keyBytes;
    }

    private static byte[] loadOrCreateKey(Path configuredPath) {
        Path path = configuredPath.toAbsolutePath().normalize();
        Path parent = path.getParent();
        if (parent == null) {
            throw new IllegalStateException("JWT secret file must have a parent directory.");
        }

        try {
            Files.createDirectories(parent);
            restrictToOwner(parent, true);
            boolean created = false;
            try {
                Files.createFile(path);
                created = true;
            } catch (FileAlreadyExistsException ignored) {
                restrictToOwner(path, false);
            }
            if (created) {
                try {
                    restrictToOwner(path, false);
                    byte[] generatedKey = new byte[32];
                    new SecureRandom().nextBytes(generatedKey);
                    try {
                        String encodedKey = java.util.Base64.getEncoder().encodeToString(generatedKey);
                        Files.writeString(
                                path,
                                encodedKey,
                                StandardCharsets.US_ASCII,
                                StandardOpenOption.TRUNCATE_EXISTING,
                                StandardOpenOption.WRITE
                        );
                    } finally {
                        Arrays.fill(generatedKey, (byte) 0);
                    }
                } catch (IOException exception) {
                    Files.deleteIfExists(path);
                    throw exception;
                }
            }
            return decodeConfiguredKey(Files.readString(path, StandardCharsets.US_ASCII).trim());
        } catch (IOException exception) {
            throw new IllegalStateException("Unable to read or create the local JWT secret file.", exception);
        }
    }

    private static void restrictToOwner(Path path, boolean directory) throws IOException {
        AclFileAttributeView aclView = Files.getFileAttributeView(path, AclFileAttributeView.class);
        if (aclView != null) {
            UserPrincipal owner = Files.getOwner(path);
            AclEntry ownerEntry = AclEntry.newBuilder()
                    .setType(AclEntryType.ALLOW)
                    .setPrincipal(owner)
                    .setPermissions(EnumSet.allOf(AclEntryPermission.class))
                    .build();
            aclView.setAcl(List.of(ownerEntry));
            return;
        }

        EnumSet<PosixFilePermission> permissions = EnumSet.of(
                PosixFilePermission.OWNER_READ,
                PosixFilePermission.OWNER_WRITE
        );
        if (directory) {
            permissions.add(PosixFilePermission.OWNER_EXECUTE);
        }
        try {
            Files.setPosixFilePermissions(path, permissions);
        } catch (UnsupportedOperationException exception) {
            throw new IOException("Unable to restrict permissions on the JWT secret path.", exception);
        }
    }

    public String issueToken(User user) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(user.getEmail())
                .claim("role", user.getRole().name())
                .claim("ver", user.getTokenVersion())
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
