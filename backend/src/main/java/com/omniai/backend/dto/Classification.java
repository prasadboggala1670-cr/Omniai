package com.omniai.backend.dto;

import com.omniai.backend.enums.Category;

public record Classification(Category category, double confidence) {
}
