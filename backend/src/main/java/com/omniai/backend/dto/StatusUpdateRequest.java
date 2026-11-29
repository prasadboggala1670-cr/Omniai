package com.omniai.backend.dto;

import com.omniai.backend.enums.ComplaintStatus;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record StatusUpdateRequest(
        @NotNull ComplaintStatus status,
        @Size(max = 500) String note
) {
}
