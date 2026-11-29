package com.omniai.backend.dto;

import com.omniai.backend.enums.ComplaintStatus;

import java.time.Instant;

public record ComplaintHistoryResponse(
        Long id,
        ComplaintStatus previousStatus,
        ComplaintStatus newStatus,
        String changedBy,
        String note,
        Instant changedAt
) {
}
