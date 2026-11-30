package com.omniai.backend.repository;

import com.omniai.backend.entity.PasswordReset;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface PasswordResetRepository extends JpaRepository<PasswordReset, Long> {
    Optional<PasswordReset> findTopByUser_IdOrderByCreatedAtDesc(Long userId);

    Optional<PasswordReset> findTopByResetTokenHashAndVerifiedTrueAndInvalidatedFalseOrderByCreatedAtDesc(
            String resetTokenHash
    );

    List<PasswordReset> findByUser_IdAndInvalidatedFalse(Long userId);

    long countByUser_IdAndCreatedAtAfter(Long userId, Instant createdAt);
}
