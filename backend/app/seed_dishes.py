"""Starter Nepali dish list.

The nutrition values are APPROXIMATE placeholders so the app works end to end. Before testing with real
users, replace them with values from the Nepalese Food Composition Table (DFTQC) through the admin panel.

Each model_label must match a line in ml/labels.txt, the classifier's class list.
"""

# (name_en, name_ne, default_serving_g, kcal, protein, carb, fat per 100 g, model_label)
DISHES = [
    ("Dal bhat tarkari (plate)", "दाल भात तरकारी", 500, 120, 4.0, 21.0, 2.5, "dal_bhat"),
    ("Bhat (steamed rice)", "भात", 250, 130, 2.7, 28.0, 0.3, "bhat"),
    ("Dal (lentil soup)", "दाल", 200, 85, 5.0, 13.0, 1.5, "dal"),
    ("Tarkari (mixed vegetable curry)", "तरकारी", 150, 80, 2.0, 9.0, 4.0, "tarkari"),
    ("Saag (leafy greens)", "साग", 100, 60, 3.0, 5.0, 3.5, "saag"),
    ("Momo (buff)", "मःम", 200, 220, 10.0, 25.0, 9.0, "momo"),
    ("Momo (chicken)", "कुखुराको मःम", 200, 200, 11.0, 24.0, 7.0, None),
    ("Momo (veg)", "तरकारी मःम", 200, 180, 5.0, 28.0, 5.0, None),
    ("Sel roti", "सेल रोटी", 80, 340, 5.0, 50.0, 13.0, "sel_roti"),
    ("Dhido", "ढिँडो", 300, 110, 3.0, 23.0, 0.8, "dhido"),
    ("Gundruk ko jhol", "गुन्द्रुकको झोल", 200, 30, 2.0, 4.0, 0.8, "gundruk"),
    ("Aloo tama", "आलु तामा", 200, 70, 2.0, 10.0, 2.5, "aloo_tama"),
    ("Chatamari", "चटामरी", 150, 190, 8.0, 25.0, 6.0, "chatamari"),
    ("Yomari", "योमरी", 100, 260, 4.0, 52.0, 4.0, "yomari"),
    ("Thukpa", "थुक्पा", 400, 90, 5.0, 12.0, 2.5, "thukpa"),
    ("Chowmein", "चाउमिन", 250, 170, 6.0, 24.0, 6.0, "chowmein"),
    ("Samosa", "समोसा", 100, 260, 5.0, 30.0, 13.0, "samosa"),
    ("Aloo dum", "आलु दम", 150, 120, 2.0, 15.0, 6.0, "aloo_dum"),
    ("Kheer (rice pudding)", "खीर", 150, 140, 4.0, 22.0, 4.0, "kheer"),
    ("Chiura (beaten rice)", "चिउरा", 60, 350, 7.0, 77.0, 1.2, "chiura"),
    ("Kukhura ko masu (chicken curry)", "कुखुराको मासु", 200, 180, 17.0, 4.0, 11.0, "chicken_curry"),
    ("Khasi ko masu (mutton curry)", "खसीको मासु", 200, 230, 18.0, 3.0, 16.0, "mutton_curry"),
    ("Aloo ko achar", "आलुको अचार", 80, 110, 2.0, 15.0, 5.0, "aloo_achar"),
    ("Bara", "बारा", 100, 220, 12.0, 22.0, 9.0, "bara"),
    ("Sukuti", "सुकुटी", 50, 380, 45.0, 5.0, 20.0, "sukuti"),
    ("Juju dhau", "जुजु धौ", 150, 150, 4.0, 18.0, 7.0, "juju_dhau"),
    ("Roti (chapati)", "रोटी", 40, 300, 9.0, 50.0, 7.0, "roti"),
    ("Pani puri", "पानीपुरी", 100, 200, 4.0, 30.0, 7.0, "pani_puri"),
    ("Lassi", "लस्सी", 250, 90, 3.0, 14.0, 2.5, None),
    ("Chiya (milk tea)", "चिया", 200, 60, 2.0, 8.0, 2.0, None),
]
