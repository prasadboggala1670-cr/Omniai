package com.omniai.backend.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record PasswordResetCompleteRequest(
        @NotBlank @Size(max = 100) String resetToken,
        @NotBlank
        @Pattern(
                regexp = "^(?=.*[a-z])(?=.*[A-Z])(?=.*\\d)(?=.*[^A-Za-z0-9]).{8,72}$",
                message = "must be 8-72 characters and include uppercase, lowercase, number, and special character"
        )
        String newPassword,
        @NotBlank @Size(max = 72) String confirmPassword
) {
}
