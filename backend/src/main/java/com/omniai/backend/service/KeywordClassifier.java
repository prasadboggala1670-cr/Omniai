package com.omniai.backend.service;

import com.omniai.backend.dto.Classification;
import com.omniai.backend.enums.Category;
import org.springframework.stereotype.Component;

import java.util.EnumMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@Component
public class KeywordClassifier {
    private static final Map<Category, List<String>> KEYWORDS = Map.of(
            Category.WATER, List.of("water", "tap", "pipe", "leak", "drinking", "supply", "borewell", "pump"),
            Category.ELECTRICITY, List.of("electricity", "power", "outage", "streetlight", "street light", "transformer", "electric", "wire", "blackout"),
            Category.ROADS, List.of("road", "pothole", "pavement", "bridge", "street", "sidewalk", "traffic", "footpath"),
            Category.SANITATION, List.of("garbage", "waste", "trash", "sewage", "drain", "drainage", "sewer", "litter", "sanitation"),
            Category.HEALTH, List.of("clinic", "hospital", "doctor", "medicine", "medical", "health", "vaccine", "ambulance", "healthcare"),
            Category.OTHER, List.of()
    );
    private static final double CONFIDENCE_THRESHOLD = 0.55;

    public Classification classify(String text) {
        String normalized = text == null ? "" : text.toLowerCase(Locale.ROOT);
        String normalizedText = " " + normalized.replaceAll("[^a-z0-9]+", " ").trim() + " ";
        EnumMap<Category, Integer> scores = new EnumMap<>(Category.class);
        KEYWORDS.forEach((category, keywords) -> {
            int score = 0;
            for (String keyword : keywords) {
                String normalizedKeyword = " " + keyword.replaceAll("[^a-z0-9]+", " ").trim() + " ";
                if (normalizedText.contains(normalizedKeyword)) {
                    score++;
                }
            }
            scores.put(category, score);
        });

        Category best = Category.OTHER;
        int bestScore = 0;
        int secondScore = 0;
        for (Category category : Category.values()) {
            int score = scores.getOrDefault(category, 0);
            if (score > bestScore) {
                secondScore = bestScore;
                bestScore = score;
                best = category;
            } else if (score > secondScore) {
                secondScore = score;
            }
        }
        if (bestScore == 0 || bestScore == secondScore) {
            return new Classification(Category.OTHER, 0.0);
        }

        double confidence = Math.min(0.99, 0.65 + 0.08 * Math.min(bestScore, 3) - 0.07 * secondScore);
        if (confidence < CONFIDENCE_THRESHOLD) {
            return new Classification(Category.OTHER, confidence);
        }
        return new Classification(best, confidence);
    }
}
