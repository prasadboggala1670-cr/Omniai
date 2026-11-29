package com.omniai.backend.repository;

import com.omniai.backend.entity.Department;
import com.omniai.backend.enums.Category;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface DepartmentRepository extends JpaRepository<Department, Long> {
    Optional<Department> findByCategory(Category category);
}
