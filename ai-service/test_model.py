from app.model import predict

TEST_CASES = [
    ("Water is leaking from the broken supply pipe near our homes.", "WATER"),
    ("The public tap has stopped delivering drinking water.", "WATER"),
    ("Please repair the village borewell pump.", "WATER"),
    ("The overhead tank is not supplying the neighborhood.", "WATER"),
    ("Our street has no water service since yesterday.", "WATER"),
    ("There is a power outage across the northern houses.", "ELECTRICITY"),
    ("A street lamp is broken outside the community hall.", "ELECTRICITY"),
    ("An exposed electric cable is hanging over the lane.", "ELECTRICITY"),
    ("The transformer is sparking beside the market.", "ELECTRICITY"),
    ("Please restore electricity to the village street.", "ELECTRICITY"),
    ("Potholes have made the road to the clinic dangerous.", "ROADS"),
    ("The village bridge needs repair after the storm.", "ROADS"),
    ("Please resurface the damaged lane near our homes.", "ROADS"),
    ("A missing traffic sign makes the junction unsafe.", "ROADS"),
    ("The footpath has collapsed beside the public square.", "ROADS"),
    ("Garbage has been piling up beside the market.", "SANITATION"),
    ("Please clean the blocked drainage channel.", "SANITATION"),
    ("The community toilet needs urgent cleaning.", "SANITATION"),
    ("Wastewater is overflowing from the roadside drain.", "SANITATION"),
    ("The rubbish collection truck skipped our neighborhood.", "SANITATION"),
    ("The village clinic has run out of basic medicine.", "HEALTH"),
    ("Please schedule a vaccination camp for local children.", "HEALTH"),
    ("An ambulance is needed for the rural health center.", "HEALTH"),
    ("The doctor is unavailable at the community dispensary.", "HEALTH"),
    ("Please arrange a public health screening camp.", "HEALTH"),
    ("The public notice board is broken at the village office.", "OTHER"),
    ("Please repair the benches in the community meeting room.", "OTHER"),
    ("The playground gate does not close properly.", "OTHER"),
    ("The village library needs evening opening hours.", "OTHER"),
    ("Please add a wheelchair ramp at the community hall.", "OTHER"),
]


def main() -> None:
    correct = sum(predict(text)[0] == expected for text, expected in TEST_CASES)
    print(f"ML synthetic sample score: {correct}/{len(TEST_CASES)}")
    if correct != len(TEST_CASES):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
