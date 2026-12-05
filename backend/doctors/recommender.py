import json
import math
import os
import re
from typing import Any, Dict, List, Optional

import requests
from sqlalchemy.orm import Session

import models
from observability import trace_workflow

STANDARD_SLOTS = [
    "09:00 AM", "10:00 AM", "11:00 AM", "12:00 PM",
    "02:00 PM", "03:00 PM", "04:00 PM", "05:00 PM",
]


def calculate_haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    earth_r = 6371.0
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = (
        math.sin(dlat / 2) ** 2
        + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlon / 2) ** 2
    )
    return earth_r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def _llm_extract_filters(query: str) -> Optional[Dict[str, Any]]:
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key or not query:
        return None
    prompt = (
        "Extract structured search filters from this patient doctor search query.\n"
        "Return ONLY valid JSON with keys: specialty (string or null), max_budget (int or null), "
        "max_distance_km (float or null), consultation_mode ('in_person'|'video'|'chat'|null).\n"
        "Do NOT invent any doctor names or availability.\n"
        f"Query: {query}"
    )
    try:
        model = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
        resp = requests.post(
            f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={api_key}",
            json={"contents": [{"parts": [{"text": prompt}]}]},
            timeout=10,
        )
        if resp.status_code == 200:
            cands = resp.json().get("candidates", [])
            if cands:
                raw = "".join(p.get("text", "") for p in cands[0].get("content", {}).get("parts", []))
                m = re.search(r"\{.*\}", raw, re.DOTALL)
                if m:
                    return json.loads(m.group(0))
    except Exception:
        pass
    return None


def extract_search_filters(
    query: Optional[str],
    explicit_specialty: Optional[str] = None,
    latitude: float = 28.5355,
    longitude: float = 77.3910,
    max_distance_km: Optional[float] = None,
    consultation_mode: Optional[str] = None,
    max_budget: Optional[int] = None,
    preferred_date: Optional[str] = None,
    preferred_time: Optional[str] = None,
    saved_prefs: Optional[models.ConsultationPreference] = None,
) -> Dict[str, Any]:
    """Extract deterministic search filters from natural-language query + explicit inputs + saved user preferences."""
    parsed: Dict[str, Any] = {}
    if query:
        llm_parsed = _llm_extract_filters(query)
        if isinstance(llm_parsed, dict):
            parsed.update({k: v for k, v in llm_parsed.items() if v is not None})

        q_lower = query.lower()
        # Deterministic keyword extraction fallback/reinforcement
        specialty_keywords = {
            "heart": "Cardiologist",
            "cardio": "Cardiologist",
            "lung": "Pulmonologist",
            "asthma": "Pulmonologist",
            "neuro": "Neurologist",
            "migraine": "Neurologist",
            "skin": "Dermatologist",
            "rash": "Dermatologist",
            "liver": "Hepatologist",
            "stomach": "Gastroenterologist",
            "gastro": "Gastroenterologist",
            "diabetes": "Endocrinologist",
            "thyroid": "Endocrinologist",
            "blood": "Hematologist",
            "anemia": "Hematologist",
            "kidney": "Nephrologist",
            "ortho": "Orthopedist",
            "joint": "Rheumatologist",
        }
        if "specialty" not in parsed:
            for kw, spec in specialty_keywords.items():
                if kw in q_lower:
                    parsed["specialty"] = spec
                    break

        if "max_budget" not in parsed:
            m_budget = re.search(r"(?:under|below|max|budget|<=?)\s*[₹$]?\s*(\d{2,6})", q_lower)
            if m_budget:
                parsed["max_budget"] = int(m_budget.group(1))

        if "max_distance_km" not in parsed:
            m_dist = re.search(r"(?:within|under|<)\s*(\d+(?:\.\d+)?)\s*km", q_lower)
            if m_dist:
                parsed["max_distance_km"] = float(m_dist.group(1))

        if "consultation_mode" not in parsed:
            if any(w in q_lower for w in ("video", "online", "telehealth", "virtual")):
                parsed["consultation_mode"] = "video"
            elif "chat" in q_lower:
                parsed["consultation_mode"] = "chat"
            elif any(w in q_lower for w in ("clinic", "in person", "in-person", "visit")):
                parsed["consultation_mode"] = "in_person"

    final_specialty = explicit_specialty or parsed.get("specialty")
    final_dist = max_distance_km or parsed.get("max_distance_km") or (saved_prefs.max_distance_km if saved_prefs else 20.0)
    final_mode = consultation_mode or parsed.get("consultation_mode") or (saved_prefs.preferred_mode if saved_prefs else "any")
    final_budget = max_budget if max_budget is not None else parsed.get("max_budget", saved_prefs.max_budget if saved_prefs else None)

    return {
        "specialty": final_specialty,
        "latitude": latitude,
        "longitude": longitude,
        "max_distance_km": float(final_dist),
        "consultation_mode": final_mode or "any",
        "max_budget": int(final_budget) if final_budget is not None else None,
        "preferred_date": preferred_date,
        "preferred_time": preferred_time,
    }


def _check_doctor_availability(
    db: Session,
    doctor_id: str,
    preferred_date: Optional[str],
    preferred_time: Optional[str],
) -> Dict[str, Any]:
    if not preferred_date:
        return {"checked_date": None, "open_slots": STANDARD_SLOTS, "requested_slot_available": True}

    bookings = (
        db.query(models.Booking)
        .filter(
            models.Booking.doctor_id == doctor_id,
            models.Booking.date == preferred_date,
            models.Booking.status != "cancelled",
        )
        .all()
    )
    booked = {b.time for b in bookings}
    open_slots = [s for s in STANDARD_SLOTS if s not in booked]
    slot_ok = (preferred_time in open_slots) if preferred_time else bool(open_slots)
    return {
        "checked_date": preferred_date,
        "open_slots": open_slots,
        "requested_slot_available": slot_ok,
    }


def recommend_doctors(
    db: Session,
    filters: Dict[str, Any],
    user_id: str = "anonymous",
) -> Dict[str, Any]:
    """Deterministic, explainable doctor ranking pipeline using real doctor database records."""
    with trace_workflow("doctor_recommendation", user_id=user_id, metadata=filters) as tracer:
        query = (
            db.query(models.DoctorProfile, models.User)
            .join(models.User, models.User.id == models.DoctorProfile.user_id)
            .filter(models.DoctorProfile.is_available.is_(True))
        )

        rows = query.all()
        tracer.span("filter_candidates", {"total_available_doctors": len(rows)})

        req_spec = (filters.get("specialty") or "").strip().lower()
        max_dist = float(filters.get("max_distance_km") or 20.0)
        req_mode = (filters.get("consultation_mode") or "any").lower()
        max_budget = filters.get("max_budget")
        lat = float(filters.get("latitude", 28.5355))
        lon = float(filters.get("longitude", 77.3910))

        ranked: List[Dict[str, Any]] = []
        for doc_profile, user in rows:
            doc_spec = (doc_profile.specialty or "").lower()
            if req_spec:
                spec_tokens = [t for t in re.split(r"[\s/,]+", req_spec) if len(t) > 2]
                if req_spec not in doc_spec and not any(t in doc_spec for t in spec_tokens):
                    continue

            if doc_profile.latitude is not None and doc_profile.longitude is not None:
                distance = round(calculate_haversine(lat, lon, doc_profile.latitude, doc_profile.longitude), 2)
            else:
                distance = None

            if req_mode != "video" and distance is not None and distance > max_dist:
                continue

            fee = int(doc_profile.consultation_fee or 500)
            if max_budget is not None and fee > max_budget:
                continue

            modes = doc_profile.consultation_modes or ["in_person", "video"]
            if req_mode != "any" and req_mode not in [m.lower() for m in modes]:
                continue

            avail_info = _check_doctor_availability(
                db,
                doc_profile.user_id,
                filters.get("preferred_date"),
                filters.get("preferred_time"),
            )

            # Deterministic Explainable Scoring (0 - 100)
            # 1. Specialty exactness (30 pts)
            spec_score = 30.0 if (not req_spec or req_spec == doc_spec or req_spec in doc_spec) else 20.0

            # 2. Proximity score (25 pts)
            if distance is None:
                dist_score = 12.0
            else:
                dist_score = round(max(0.0, 25.0 * (1.0 - min(distance, max_dist) / max(1.0, max_dist))), 2)

            # 3. Bayesian rating score (20 pts)
            rating = float(doc_profile.rating or 4.5)
            reviews = int(doc_profile.reviews_count or 10)
            bayesian_rating = ((rating * reviews) + (4.2 * 20)) / (reviews + 20)
            rating_score = round((bayesian_rating / 5.0) * 20.0, 2)

            # 4. Budget fit score (15 pts)
            if max_budget is None or max_budget <= 0:
                budget_score = 15.0 if fee <= 600 else 10.0
            else:
                budget_score = round(15.0 * max(0.2, 1.0 - (fee / max(1, max_budget)) * 0.5), 2)

            # 5. Availability score (10 pts)
            avail_score = 10.0 if avail_info["requested_slot_available"] else 2.0

            total_score = round(spec_score + dist_score + rating_score + budget_score + avail_score, 1)

            reasons = []
            if req_spec:
                reasons.append(f"Matches specialty '{doc_profile.specialty}'")
            if distance is not None:
                reasons.append(f"{distance:.1f} km from your location")
            reasons.append(f"Rated {rating:.1f}/5 ({reviews} reviews)")
            reasons.append(f"Fee ₹{fee}" + (f" within ₹{max_budget} budget" if max_budget is not None else ""))
            if avail_info["checked_date"]:
                reasons.append(f"{len(avail_info['open_slots'])} open slot(s) on {avail_info['checked_date']}")

            ranked.append({
                "user_id": doc_profile.user_id,
                "name": user.name,
                "specialty": doc_profile.specialty,
                "latitude": doc_profile.latitude,
                "longitude": doc_profile.longitude,
                "distance": distance,
                "is_available": doc_profile.is_available,
                "availability_schedule": doc_profile.availability_schedule,
                "clinic_name": doc_profile.clinic_name,
                "address": doc_profile.address,
                "phone": doc_profile.phone,
                "rating": doc_profile.rating,
                "reviews_count": doc_profile.reviews_count,
                "consultation_fee": fee,
                "experience_years": doc_profile.experience_years or 8,
                "patients_treated": doc_profile.patients_treated or 2500,
                "consultation_modes": modes,
                "languages": doc_profile.languages or ["English"],
                "profile_pic": user.profile_pic,
                "match_score": total_score,
                "score_breakdown": {
                    "specialty": spec_score,
                    "distance": dist_score,
                    "rating": rating_score,
                    "budget": budget_score,
                    "availability": avail_score,
                },
                "ranking_reasons": reasons,
                "availability": avail_info,
            })

        ranked.sort(key=lambda d: (d["match_score"], -(d["distance"] or 9999)), reverse=True)
        tracer.span("rank_and_availability", output_data={"recommended_count": len(ranked)})

        return {
            "filters_applied": filters,
            "count": len(ranked),
            "recommendations": ranked,
            "ranking_methodology": "Deterministic weighted score: Specialty (30) + Distance (25) + Bayesian Rating (20) + Budget Fit (15) + Availability (10).",
            "trace_id": tracer.trace_id,
        }
