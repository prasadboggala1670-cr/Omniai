package com.omniai.backend.service;

import com.omniai.backend.dto.Classification;
import com.omniai.backend.dto.ComplaintCreateRequest;
import com.omniai.backend.dto.ComplaintHistoryResponse;
import com.omniai.backend.dto.ComplaintResponse;
import com.omniai.backend.dto.StatsResponse;
import com.omniai.backend.entity.Complaint;
import com.omniai.backend.entity.ComplaintHistory;
import com.omniai.backend.entity.Department;
import com.omniai.backend.entity.User;
import com.omniai.backend.enums.Category;
import com.omniai.backend.enums.ComplaintStatus;
import com.omniai.backend.repository.ComplaintHistoryRepository;
import com.omniai.backend.repository.ComplaintRepository;
import com.omniai.backend.repository.DepartmentRepository;
import com.omniai.backend.repository.UserRepository;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

@Service
public class ComplaintService {
    private static final Map<ComplaintStatus, Set<ComplaintStatus>> ALLOWED_TRANSITIONS = Map.of(
            ComplaintStatus.SUBMITTED, Set.of(ComplaintStatus.ASSIGNED),
            ComplaintStatus.ASSIGNED, Set.of(ComplaintStatus.IN_PROGRESS),
            ComplaintStatus.IN_PROGRESS, Set.of(ComplaintStatus.RESOLVED),
            ComplaintStatus.RESOLVED, Set.of(ComplaintStatus.CLOSED),
            ComplaintStatus.CLOSED, Set.of()
    );

    private final ComplaintRepository complaintRepository;
    private final ComplaintHistoryRepository historyRepository;
    private final DepartmentRepository departmentRepository;
    private final UserRepository userRepository;
    private final ComplaintClassifierService classifierService;

    public ComplaintService(
            ComplaintRepository complaintRepository,
            ComplaintHistoryRepository historyRepository,
            DepartmentRepository departmentRepository,
            UserRepository userRepository,
            ComplaintClassifierService classifierService
    ) {
        this.complaintRepository = complaintRepository;
        this.historyRepository = historyRepository;
        this.departmentRepository = departmentRepository;
        this.userRepository = userRepository;
        this.classifierService = classifierService;
    }

    @Transactional
    public ComplaintResponse submit(String email, ComplaintCreateRequest request) {
        User reporter = requireUser(email);
        Classification classification = classifierService.classify(request.title() + " " + request.description());
        Department department = departmentRepository.findByCategory(classification.category())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Department setup is incomplete."));

        Complaint complaint = new Complaint();
        complaint.setTitle(request.title().trim());
        complaint.setDescription(request.description().trim());
        complaint.setCategory(classification.category());
        complaint.setConfidence(classification.confidence());
        complaint.setStatus(ComplaintStatus.SUBMITTED);
        complaint.setCreatedBy(reporter);
        complaint.setDepartment(department);

        ComplaintHistory initialHistory = new ComplaintHistory();
        initialHistory.setComplaint(complaint);
        initialHistory.setChangedBy(reporter);
        initialHistory.setNewStatus(ComplaintStatus.SUBMITTED);
        initialHistory.setNote("Complaint submitted.");
        complaint.getHistory().add(initialHistory);
        return toResponse(complaintRepository.save(complaint));
    }

    @Transactional(readOnly = true)
    public List<ComplaintResponse> myComplaints(String email) {
        return complaintRepository.findByCreatedByEmailIgnoreCaseOrderByCreatedAtDesc(email)
                .stream()
                .map(this::toResponse)
                .toList();
    }

    @Transactional(readOnly = true)
    public ComplaintResponse myComplaint(String email, Long id) {
        Complaint complaint = complaintRepository.findByIdAndCreatedByEmailIgnoreCase(id, email)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Complaint not found."));
        return toResponse(complaint);
    }

    @Transactional(readOnly = true)
    public List<ComplaintResponse> adminComplaints(
            ComplaintStatus status,
            Category category,
            String department
    ) {
        Specification<Complaint> specification = (root, query, criteriaBuilder) -> criteriaBuilder.conjunction();
        if (status != null) {
            specification = specification.and((root, query, criteriaBuilder) ->
                    criteriaBuilder.equal(root.get("status"), status));
        }
        if (category != null) {
            specification = specification.and((root, query, criteriaBuilder) ->
                    criteriaBuilder.equal(root.get("category"), category));
        }
        if (department != null && !department.isBlank()) {
            String search = "%" + department.trim().toLowerCase(Locale.ROOT) + "%";
            specification = specification.and((root, query, criteriaBuilder) ->
                    criteriaBuilder.like(criteriaBuilder.lower(root.join("department").get("name")), search));
        }
        return complaintRepository.findAll(specification, Sort.by(Sort.Direction.DESC, "createdAt"))
                .stream()
                .map(this::toResponse)
                .toList();
    }

    @Transactional
    public ComplaintResponse updateStatus(Long id, String adminEmail, ComplaintStatus nextStatus, String note) {
        Complaint complaint = complaintRepository.findById(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Complaint not found."));
        if (!ALLOWED_TRANSITIONS.getOrDefault(complaint.getStatus(), Set.of()).contains(nextStatus)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Invalid complaint status transition."
            );
        }

        User admin = requireUser(adminEmail);
        ComplaintStatus previousStatus = complaint.getStatus();
        complaint.setStatus(nextStatus);
        ComplaintHistory history = new ComplaintHistory();
        history.setComplaint(complaint);
        history.setChangedBy(admin);
        history.setPreviousStatus(previousStatus);
        history.setNewStatus(nextStatus);
        history.setNote(note == null || note.isBlank() ? null : note.trim());
        complaint.getHistory().add(history);
        return toResponse(complaintRepository.save(complaint));
    }

    @Transactional(readOnly = true)
    public List<ComplaintHistoryResponse> history(Long id) {
        if (!complaintRepository.existsById(id)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Complaint not found.");
        }
        return historyRepository.findByComplaintIdOrderByChangedAtAsc(id).stream()
                .map(entry -> new ComplaintHistoryResponse(
                        entry.getId(),
                        entry.getPreviousStatus(),
                        entry.getNewStatus(),
                        entry.getChangedBy().getName(),
                        entry.getNote(),
                        entry.getChangedAt()
                ))
                .toList();
    }

    @Transactional(readOnly = true)
    public StatsResponse stats() {
        Map<String, Long> byStatus = new LinkedHashMap<>();
        for (ComplaintStatus status : ComplaintStatus.values()) {
            byStatus.put(status.name(), complaintRepository.countByStatus(status));
        }
        Map<String, Long> byCategory = new LinkedHashMap<>();
        for (Category category : Category.values()) {
            byCategory.put(category.name(), complaintRepository.countByCategory(category));
        }
        return new StatsResponse(complaintRepository.count(), byStatus, byCategory);
    }

    private User requireUser(String email) {
        return userRepository.findByEmailIgnoreCase(email)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Account not found."));
    }

    private ComplaintResponse toResponse(Complaint complaint) {
        return new ComplaintResponse(
                complaint.getId(),
                complaint.getTitle(),
                complaint.getDescription(),
                complaint.getCategory(),
                complaint.getStatus(),
                complaint.getConfidence(),
                complaint.getDepartment() == null ? null : complaint.getDepartment().getName(),
                complaint.getCreatedBy().getName(),
                complaint.getCreatedAt(),
                complaint.getUpdatedAt()
        );
    }
}
