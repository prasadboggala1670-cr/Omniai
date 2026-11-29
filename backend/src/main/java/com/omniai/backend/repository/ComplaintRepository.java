package com.omniai.backend.repository;

import com.omniai.backend.entity.Complaint;
import com.omniai.backend.enums.Category;
import com.omniai.backend.enums.ComplaintStatus;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

import java.util.List;
import java.util.Optional;

public interface ComplaintRepository extends JpaRepository<Complaint, Long>, JpaSpecificationExecutor<Complaint> {
    List<Complaint> findByCreatedByEmailIgnoreCaseOrderByCreatedAtDesc(String email);

    Optional<Complaint> findByIdAndCreatedByEmailIgnoreCase(Long id, String email);

    long countByStatus(ComplaintStatus status);

    long countByCategory(Category category);
}
