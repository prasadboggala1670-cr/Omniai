package com.omniai.backend.dto;

import com.omniai.backend.enums.Category;
import com.omniai.backend.enums.ComplaintStatus;

import java.time.Instant;

public record ComplaintResponse(
        Long id,
        String title,
        String description,
        Category category,
        ComplaintStatus status,
        double confidence,
        String department,
        String submittedBy,
        Instant createdAt,
        Instant updatedAt
) {
}
