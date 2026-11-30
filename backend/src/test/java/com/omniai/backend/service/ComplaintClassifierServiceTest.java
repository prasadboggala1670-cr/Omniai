package com.omniai.backend.service;

import com.omniai.backend.dto.Classification;
import com.omniai.backend.enums.Category;
import org.junit.jupiter.api.Test;
import org.springframework.web.client.RestTemplate;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class ComplaintClassifierServiceTest {
    @Test
    void usesKeywordClassifierWhenAiPredictsOtherForRecognizedComplaint() {
        RestTemplate restTemplate = mock(RestTemplate.class);
        when(restTemplate.postForObject(
                eq("http://localhost:8000/predict"),
                anyMap(),
                eq(ComplaintClassifierService.AiPrediction.class)
        )).thenReturn(new ComplaintClassifierService.AiPrediction("OTHER", 0.9));
        ComplaintClassifierService service = new ComplaintClassifierService(
                restTemplate,
                new KeywordClassifier(),
                "http://localhost:8000",
                0.55
        );

        Classification result = service.classify("Street light not working on main road");

        assertEquals(Category.ELECTRICITY, result.category());
    }
}
