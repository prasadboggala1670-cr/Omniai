package com.omniai.backend.controller;

import com.omniai.backend.dto.ComplaintHistoryResponse;
import com.omniai.backend.dto.ComplaintResponse;
import com.omniai.backend.dto.StatsResponse;
import com.omniai.backend.dto.StatusUpdateRequest;
import com.omniai.backend.enums.Category;
import com.omniai.backend.enums.ComplaintStatus;
import com.omniai.backend.service.ComplaintService;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping("/api/admin")
public class AdminController {
    private final ComplaintService complaintService;

    public AdminController(ComplaintService complaintService) {
        this.complaintService = complaintService;
    }

    @GetMapping("/complaints")
    public List<ComplaintResponse> complaints(
            @RequestParam(required = false) ComplaintStatus status,
            @RequestParam(required = false) Category category,
            @RequestParam(required = false) String department
    ) {
        return complaintService.adminComplaints(status, category, department);
    }

    @PatchMapping("/complaints/{id}/status")
    public ComplaintResponse updateStatus(
            @PathVariable Long id,
            @AuthenticationPrincipal String adminEmail,
            @Valid @RequestBody StatusUpdateRequest request
    ) {
        return complaintService.updateStatus(id, adminEmail, request.status(), request.note());
    }

    @GetMapping("/complaints/{id}/history")
    public List<ComplaintHistoryResponse> history(@PathVariable Long id) {
        return complaintService.history(id);
    }

    @GetMapping("/stats")
    public StatsResponse stats() {
        return complaintService.stats();
    }
}
