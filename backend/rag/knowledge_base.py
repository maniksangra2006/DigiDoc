"""Curated trusted public-health knowledge base derived from WHO, CDC, NIH/MedlinePlus, and official clinical guidelines."""

TRUSTED_MEDICAL_DOCUMENTS = [
    {
        "doc_id": "who_hypertension_2023",
        "title": "Hypertension and Cardiovascular Health Guidelines",
        "source_name": "World Health Organization (WHO)",
        "source_url": "https://www.who.int/news-room/fact-sheets/detail/hypertension",
        "category": "cardiology",
        "content": (
            "Hypertension, or high blood pressure, occurs when the pressure in blood vessels is consistently elevated "
            "(140/90 mmHg or higher on two separate days). Normal adult blood pressure is typically below 120/80 mmHg. "
            "Many people with hypertension experience no symptoms, though severe elevations can cause headaches, chest pain, "
            "dizziness, or shortness of breath. Evidence-based lifestyle measures include reducing dietary sodium to under 2 grams "
            "per day, eating a balanced diet rich in fruits and vegetables, regular physical activity, avoiding tobacco, and "
            "limiting alcohol. A licensed clinician determines whether antihypertensive medication is appropriate based on overall "
            "cardiovascular risk. Warning signs such as chest pain, sudden weakness, or severe shortness of breath require urgent emergency evaluation."
        ),
    },
    {
        "doc_id": "nih_cbc_hematology",
        "title": "Complete Blood Count (CBC): Hemoglobin, WBC, and Platelets",
        "source_name": "NIH MedlinePlus",
        "source_url": "https://medlineplus.gov/lab-tests/complete-blood-count-cbc/",
        "category": "hematology",
        "content": (
            "A Complete Blood Count (CBC) measures red blood cells, white blood cells (WBC), hemoglobin, hematocrit, and platelets. "
            "Hemoglobin carries oxygen from the lungs to tissues; reference intervals vary by laboratory, age, and biological sex "
            "(commonly around 13.5-17.5 g/dL for adult males and 12.0-15.5 g/dL for adult females, though lab-specific ranges apply). "
            "Low hemoglobin may reflect anemia, iron deficiency, blood loss, or chronic illness, while elevated levels can occur with "
            "dehydration or high-altitude adaptation. White blood cells (WBC) help fight infection; elevated counts can happen during "
            "infections or inflammation, and low counts can be linked to viral illnesses or medications. Platelets assist with blood clotting; "
            "values outside the laboratory reference interval should always be interpreted alongside clinical history and other lab markers by a physician."
        ),
    },
    {
        "doc_id": "who_diabetes_glucose",
        "title": "Diabetes, Blood Glucose, and HbA1c Overview",
        "source_name": "World Health Organization (WHO) & NIDDK",
        "source_url": "https://www.who.int/news-room/fact-sheets/detail/diabetes",
        "category": "endocrinology",
        "content": (
            "Blood glucose and glycated hemoglobin (HbA1c) are key metabolic markers. Fasting plasma glucose is commonly evaluated "
            "against standard diagnostic thresholds (typically normal below 100 mg/dL or 5.6 mmol/L, with lab-specific units and methods). "
            "HbA1c reflects average blood glucose over the preceding 2 to 3 months; values below 5.7% are generally considered normal, "
            "5.7%-6.4% may indicate prediabetes, and 6.5% or higher on confirmatory testing aligns with diabetes criteria. "
            "Symptoms of elevated blood sugar include increased thirst, frequent urination, fatigue, and blurred vision. "
            "Hypoglycemia (abnormally low blood sugar, often below 70 mg/dL) can cause shakiness, sweating, confusion, or dizziness. "
            "Any single abnormal glucose or HbA1c measurement requires clinical confirmation by a doctor or endocrinologist."
        ),
    },
    {
        "doc_id": "niddk_liver_kidney_panel",
        "title": "Liver Function (ALT, AST, Bilirubin) and Kidney Function (Creatinine, eGFR)",
        "source_name": "NIH NIDDK / MedlinePlus",
        "source_url": "https://medlineplus.gov/lab-tests/liver-function-tests/",
        "category": "hepatology_nephrology",
        "content": (
            "Liver function panels typically assess enzymes such as Alanine Aminotransferase (ALT), Aspartate Aminotransferase (AST), "
            "Alkaline Phosphatase (ALP), and total/direct Bilirubin. Mild elevations in ALT or AST can result from fatty liver, medications, "
            "alcohol use, viral hepatitis, or intense exercise, while elevated bilirubin can cause yellowing of the skin or eyes (jaundice). "
            "Kidney function tests include Serum Creatinine, Blood Urea Nitrogen (BUN), and estimated Glomerular Filtration Rate (eGFR). "
            "Creatinine levels depend on muscle mass, hydration, age, and laboratory assay. Isolated mild deviations do not establish a diagnosis "
            "and must be interpreted with clinical context, urinalysis, and repeat testing as ordered by a physician."
        ),
    },
    {
        "doc_id": "nhlbi_lipid_panel",
        "title": "Cholesterol and Lipid Panel Reference Information",
        "source_name": "NIH National Heart, Lung, and Blood Institute (NHLBI)",
        "source_url": "https://www.nhlbi.nih.gov/health/blood-cholesterol",
        "category": "cardiology",
        "content": (
            "A lipid panel measures Total Cholesterol, Low-Density Lipoprotein (LDL) cholesterol, High-Density Lipoprotein (HDL) cholesterol, "
            "and Triglycerides. For many adults, desirable total cholesterol is below 200 mg/dL, optimal LDL is typically under 100 mg/dL "
            "(lower targets may apply for high cardiovascular risk), and triglycerides are generally desirable below 150 mg/dL, though "
            "laboratory ranges and personal risk targets differ. Heart-healthy nutrition, soluble fiber, physical activity, and avoiding smoking "
            "support healthy lipid levels. A cardiologist or primary care clinician interprets lipid values alongside blood pressure and family history."
        ),
    },
    {
        "doc_id": "who_respiratory_asthma_pneumonia",
        "title": "Respiratory Health: Asthma, Pneumonia, and Breathlessness Guidance",
        "source_name": "World Health Organization (WHO)",
        "source_url": "https://www.who.int/news-room/fact-sheets/detail/asthma",
        "category": "pulmonology",
        "content": (
            "Asthma causes chronic inflammation and narrowing of the bronchial airways, resulting in wheezing, coughing, chest tightness, "
            "and shortness of breath. Pneumonia is an acute lower respiratory infection affecting the lung alveoli, often presenting with cough, "
            "fever, chills, phlegm, and labored breathing. Avoiding tobacco smoke, indoor air pollutants, and known allergens supports lung health. "
            "Seek immediate emergency medical care if breathlessness occurs at rest, lips or nails appear bluish, fever is persistently high with "
            "chest pain, or oxygen saturation drops below normal levels."
        ),
    },
    {
        "doc_id": "ninds_migraine_neurology",
        "title": "Migraine, Vertigo, and Neurological Warning Signs",
        "source_name": "NIH National Institute of Neurological Disorders and Stroke (NINDS)",
        "source_url": "https://www.ninds.nih.gov/health-information/disorders/migraine",
        "category": "neurology",
        "content": (
            "Migraine is a neurological condition marked by recurrent moderate-to-severe throbbing headache, frequently one-sided, and often "
            "accompanied by nausea, vomiting, or sensitivity to light and sound. Common triggers include irregular sleep, dehydration, stress, "
            "and certain foods. Vertigo creates a false sensation of spinning, often linked to inner ear balance disorders such as Benign Paroxysmal "
            "Positional Vertigo (BPPV). Sudden severe 'thunderclap' headache, facial drooping, slurred speech, confusion, or weakness on one side "
            "of the body are medical emergencies requiring immediate stroke evaluation."
        ),
    },
    {
        "doc_id": "who_infectious_fever_hydration",
        "title": "Fever, Vector-Borne Illness (Dengue, Malaria), and Supportive Hydration",
        "source_name": "World Health Organization (WHO)",
        "source_url": "https://www.who.int/news-room/fact-sheets/detail/dengue-and-severe-dengue",
        "category": "infectious_disease",
        "content": (
            "Acute febrile illnesses such as viral infections, dengue, malaria, and typhoid share overlapping symptoms including fever, headache, "
            "fatigue, body aches, nausea, and chills, making laboratory testing essential for accurate identification. Supportive care emphasizes "
            "oral hydration (water, oral rehydration solution) and rest. In suspected dengue, warning signs such as persistent vomiting, severe "
            "abdominal pain, mucosal bleeding, or rapidly falling platelet counts require urgent hospital assessment. Self-prescribing antibiotics "
            "without clinical evaluation is discouraged."
        ),
    },
    {
        "doc_id": "ata_thyroid_tsh",
        "title": "Thyroid Function Tests: TSH and Free T4",
        "source_name": "NIH MedlinePlus / NIDDK",
        "source_url": "https://medlineplus.gov/lab-tests/tsh-thyroid-stimulating-hormone-test/",
        "category": "endocrinology",
        "content": (
            "Thyroid-Stimulating Hormone (TSH) regulates thyroid hormone production. Elevated TSH with low Free T4 typically aligns with "
            "hypothyroidism (which can cause fatigue, weight gain, cold sensitivity, and dry skin), whereas suppressed TSH with high Free T4 "
            "can reflect hyperthyroidism (linked to weight loss, palpitations, anxiety, and heat intolerance). Reference ranges vary by assay "
            "and pregnancy status (commonly ~0.4-4.0 mIU/L for TSH). An endocrinologist evaluates TSH alongside Free T4 and clinical symptoms."
        ),
    },
    {
        "doc_id": "cdc_emergency_red_flags",
        "title": "Emergency Red-Flag Symptoms Requiring Immediate Medical Attention",
        "source_name": "Centers for Disease Control and Prevention (CDC)",
        "source_url": "https://www.cdc.gov/",
        "category": "emergency",
        "content": (
            "Automated symptom tools and health assistants cannot replace emergency or clinical care. Seek immediate emergency medical attention "
            "if someone experiences chest pain or pressure radiating to the arm or jaw, severe difficulty breathing, sudden weakness or numbness "
            "on one side of the face or body, slurred speech, altered consciousness or coma, uncontrolled bleeding, high fever with stiff neck, "
            "or severe allergic swelling of the lips or throat."
        ),
    },
]
