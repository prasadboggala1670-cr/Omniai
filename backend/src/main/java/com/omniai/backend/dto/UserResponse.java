package com.omniai.backend.dto;

import com.omniai.backend.enums.Role;

public record UserResponse(Long id, String name, String email, Role role) {
}
