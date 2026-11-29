package com.omniai.backend.service;

import com.omniai.backend.dto.Classification;
import com.omniai.backend.enums.Category;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.MethodSource;

import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class KeywordClassifierTest {
    private final KeywordClassifier classifier = new KeywordClassifier();

    @ParameterizedTest
    @MethodSource("samples")
    void classifiesRepresentativeAndEdgeComplaints(String text, Category expected) {
        Classification result = classifier.classify(text);

        assertEquals(expected, result.category());
        if (expected != Category.OTHER) {
            assertTrue(result.confidence() >= 0.55);
        }
    }

    static Stream<Arguments> samples() {
        return Stream.of(
                Arguments.of("The tap has no water in the village.", Category.WATER),
                Arguments.of("A water pipe has been leaking since morning.", Category.WATER),
                Arguments.of("Our drinking water supply is irregular.", Category.WATER),
                Arguments.of("The borewell pump is broken.", Category.WATER),
                Arguments.of("Electricity power outage in ward four.", Category.ELECTRICITY),
                Arguments.of("The transformer failed after the blackout.", Category.ELECTRICITY),
                Arguments.of("Please repair the streetlight beside the school.", Category.ELECTRICITY),
                Arguments.of("A damaged electric wire caused the power cut.", Category.ELECTRICITY),
                Arguments.of("A deep pothole blocks the village road.", Category.ROADS),
                Arguments.of("The bridge pavement is cracked.", Category.ROADS),
                Arguments.of("The sidewalk on this street is unsafe.", Category.ROADS),
                Arguments.of("Traffic cannot pass because the road is flooded.", Category.ROADS),
                Arguments.of("Garbage collection was missed today.", Category.SANITATION),
                Arguments.of("Sewage is overflowing from the drain.", Category.SANITATION),
                Arguments.of("Please remove litter and waste from the market.", Category.SANITATION),
                Arguments.of("The village sewer needs sanitation repair.", Category.SANITATION),
                Arguments.of("The clinic needs a doctor.", Category.HEALTH),
                Arguments.of("The hospital has no medicine.", Category.HEALTH),
                Arguments.of("Please arrange a vaccine at the health center.", Category.HEALTH),
                Arguments.of("An ambulance is needed for this emergency.", Category.HEALTH),
                Arguments.of("Both public taps and pipes are leaking.", Category.WATER),
                Arguments.of("A waterr faucetts is leeking near the home.", Category.WATER),
                Arguments.of("The borewells and handpumps have no supply.", Category.WATER),
                Arguments.of("Several street lights, bulbs, and fuses have failed.", Category.ELECTRICITY),
                Arguments.of("An electicity cable and transformer need repair.", Category.ELECTRICITY),
                Arguments.of("Potholes and damaged roadways block the lanes.", Category.ROADS),
                Arguments.of("The briges and sidewalks are unsafe.", Category.ROADS),
                Arguments.of("Garbadge bins and sewer drains are overflowing.", Category.SANITATION),
                Arguments.of("The toilets and latrines need rubbish collection.", Category.SANITATION),
                Arguments.of("A water leak and a road pothole are both urgent.", Category.OTHER),
                Arguments.of("The power cable and garbage drain both need attention.", Category.OTHER),
                Arguments.of("Water, road, clinic, and garbage problems need help.", Category.OTHER),
                Arguments.of("A leaking pipe is beside a blocked sewer drain.", Category.OTHER),
                Arguments.of("Please improve the village services soon.", Category.OTHER),
                Arguments.of("The public notice needs updating.", Category.OTHER)
        );
    }

    @org.junit.jupiter.api.Test
    void doesNotInventCategoryForUnrecognizedText() {
        assertEquals(Category.OTHER, classifier.classify("The village needs better public services.").category());
    }

    @org.junit.jupiter.api.Test
    void returnsOtherForAmbiguousText() {
        assertEquals(Category.OTHER, classifier.classify("Road water and clinic access need attention.").category());
    }
}
