package com.omniai.backend.config;

import com.omniai.backend.entity.Department;
import com.omniai.backend.enums.Category;
import com.omniai.backend.repository.DepartmentRepository;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

@Component
public class DepartmentBootstrap implements ApplicationRunner {
    private static final Map<Category, String> DEPARTMENTS = Map.of(
            Category.WATER, "Water Supply",
            Category.ELECTRICITY, "Electrical Services",
            Category.ROADS, "Roads and Transport",
            Category.SANITATION, "Sanitation",
            Category.HEALTH, "Public Health",
            Category.OTHER, "General Services"
    );

    private final DepartmentRepository departmentRepository;

    public DepartmentBootstrap(DepartmentRepository departmentRepository) {
        this.departmentRepository = departmentRepository;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments arguments) {
        DEPARTMENTS.forEach((category, name) -> departmentRepository.findByCategory(category).orElseGet(() -> {
            Department department = new Department();
            department.setCategory(category);
            department.setName(name);
            return departmentRepository.save(department);
        }));
    }
}
