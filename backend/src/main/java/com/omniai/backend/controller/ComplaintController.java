package com.omniai.backend.controller;

import com.omniai.backend.dto.ComplaintCreateRequest;
import com.omniai.backend.dto.ComplaintResponse;
import com.omniai.backend.service.ComplaintService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping("/api/complaints")
public class ComplaintController {
    private final ComplaintService complaintService;

    public ComplaintController(ComplaintService complaintService) {
        this.complaintService = complaintService;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ComplaintResponse submit(
            @AuthenticationPrincipal String email,
            @Valid @RequestBody ComplaintCreateRequest request
    ) {
        return complaintService.submit(email, request);
    }

    @GetMapping("/my")
    public List<ComplaintResponse> mine(@AuthenticationPrincipal String email) {
        return complaintService.myComplaints(email);
    }

    @GetMapping("/{id}")
    public ComplaintResponse mineById(@AuthenticationPrincipal String email, @PathVariable Long id) {
        return complaintService.myComplaint(email, id);
    }
}
