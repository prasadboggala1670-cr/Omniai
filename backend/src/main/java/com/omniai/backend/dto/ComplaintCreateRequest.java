package com.omniai.backend.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record ComplaintCreateRequest(
        @NotBlank @Size(max = 140) String title,
        @NotBlank @Size(max = 4000) String description
) {
}
