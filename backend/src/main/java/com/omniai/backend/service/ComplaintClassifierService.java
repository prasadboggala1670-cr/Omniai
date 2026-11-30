package com.omniai.backend.service;

import com.omniai.backend.dto.Classification;
import com.omniai.backend.enums.Category;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

import java.util.Map;
import java.util.Locale;

@Service
public class ComplaintClassifierService {
    private static final Logger LOGGER = LoggerFactory.getLogger(ComplaintClassifierService.class);

    private final RestTemplate restTemplate;
    private final KeywordClassifier keywordClassifier;
    private final String aiUrl;
    private final double confidenceThreshold;

    public ComplaintClassifierService(
            RestTemplate aiRestTemplate,
            KeywordClassifier keywordClassifier,
            @Value("${app.ai-service.url:http://localhost:8000}") String aiUrl,
            @Value("${app.classifier.confidence-threshold:0.55}") double confidenceThreshold
    ) {
        this.restTemplate = aiRestTemplate;
        this.keywordClassifier = keywordClassifier;
        this.aiUrl = aiUrl.replaceAll("/+$", "");
        this.confidenceThreshold = confidenceThreshold;
    }

    public Classification classify(String text) {
        try {
            AiPrediction prediction = restTemplate.postForObject(
                    aiUrl + "/predict",
                    Map.of("text", text),
                    AiPrediction.class
            );
            if (prediction != null && prediction.category() != null
                    && prediction.confidence() >= confidenceThreshold) {
                Category category = Category.valueOf(prediction.category().trim().toUpperCase(Locale.ROOT));
                if (category == Category.OTHER) {
                    return keywordClassifier.classify(text);
                }
                return new Classification(category, prediction.confidence());
            }
        } catch (RestClientException | IllegalArgumentException exception) {
            LOGGER.debug("AI classifier unavailable or returned an unusable prediction; using keyword classifier.");
        }
        return keywordClassifier.classify(text);
    }

    public record AiPrediction(String category, double confidence) {
    }
}
