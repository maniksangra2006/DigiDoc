import 'dart:convert';
import 'package:digidoc/config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiService {
  static Future<Map<String, String>> _getHeaders({
    String? forceRole,
    String? forceSpecialty,
  }) async {
    String token = AppConfig.authToken ?? '';

    if (token.isEmpty && AppConfig.useDevMode) {
      final role = forceRole ?? AppConfig.mockRole ?? 'patient';
      final spec = forceSpecialty ?? AppConfig.mockSpecialty ?? 'General';
      final uid = AppConfig.mockUid ?? 'mock_uid';
      final email = AppConfig.mockEmail ?? 'user@example.com';
      token = 'dev-token-$role-$spec-$uid-$email';
    }

    return {
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // ── Simple Email Auth ──────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> registerEmail({
    required String email,
    required String password,
    required String name,
    required String role,
    String? specialty,
    bool consentAccepted = true,
  }) async {
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'email': email.trim(),
        'password': password,
        'name': name.trim(),
        'role': role,
        if (specialty != null && specialty.isNotEmpty) 'specialty': specialty,
        'consent_accepted': consentAccepted,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<Map<String, dynamic>> loginEmail({
    required String email,
    required String password,
    String? role,
  }) async {
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'email': email.trim(),
        'password': password,
        if (role != null) 'role': role,
      }),
    );

    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static String _extractErrorDetail(String body, int statusCode) {
    try {
      final parsed = json.decode(body);
      if (parsed is Map && parsed['detail'] != null) {
        return parsed['detail'].toString();
      }
    } catch (_) {}
    return 'Request failed ($statusCode)';
  }

  static Future<Map<String, dynamic>?> syncUser({
    String? role,
    String? specialty,
  }) async {
    try {
      final headers = await _getHeaders(
        forceRole: role,
        forceSpecialty: specialty,
      );
      var url = '${AppConfig.baseUrl}/api/auth/sync';
      if (role != null) {
        url += '?role=$role';
        if (specialty != null) {
          url += '&specialty=${Uri.encodeComponent(specialty)}';
        }
      } else if (specialty != null) {
        url += '?specialty=${Uri.encodeComponent(specialty)}';
      }

      final response = await http.post(Uri.parse(url), headers: headers);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('[ApiService] syncUser exception: $e');
      return null;
    }
  }

  // ── Phase 1: Consents, Preferences & Audit Logs ────────────────────────────

  static Future<List<Map<String, dynamic>>> getConsents() async {
    final headers = await _getHeaders();
    final response = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/consents'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      final list = json.decode(response.body) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<Map<String, dynamic>> updateConsent({
    required String consentType,
    required bool granted,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/consents'),
      headers: headers,
      body: json.encode({'consent_type': consentType, 'granted': granted}),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<List<Map<String, dynamic>>> getAuditLogs() async {
    final headers = await _getHeaders();
    final response = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/audit-logs'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      final list = json.decode(response.body) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  // ── Phase 2: Medical Information RAG ───────────────────────────────────────

  static Future<Map<String, dynamic>> queryMedicalRag(
    String question, {
    int topK = 4,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/rag/query'),
      headers: headers,
      body: json.encode({'question': question, 'top_k': topK}),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  // ── Phase 3: Medical Report Analysis ───────────────────────────────────────

  static Future<Map<String, dynamic>> analyzeTextReport({
    required String filename,
    required String rawText,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/reports/analyze-text'),
      headers: headers,
      body: json.encode({'filename': filename, 'raw_text': rawText}),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<List<Map<String, dynamic>>> getMedicalReports() async {
    final headers = await _getHeaders();
    final response = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/reports'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      final list = json.decode(response.body) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  // ── Phase 4: Doctor Profile & Intelligent Recommendation ───────────────────

  static Future<bool> updateDoctorProfile({
    required String specialty,
    required double latitude,
    required double longitude,
    required bool isAvailable,
    required String availabilitySchedule,
    String? clinicName,
    String? address,
    String? phone,
    double? rating,
    int? reviewsCount,
    int? consultationFee,
    int? experienceYears,
    List<String>? consultationModes,
  }) async {
    try {
      final headers = await _getHeaders(
        forceRole: 'doctor',
        forceSpecialty: specialty,
      );
      final Map<String, dynamic> payload = {
        'specialty': specialty,
        'latitude': latitude,
        'longitude': longitude,
        'is_available': isAvailable,
        'availability_schedule': availabilitySchedule,
      };
      if (clinicName != null) payload['clinic_name'] = clinicName;
      if (address != null) payload['address'] = address;
      if (phone != null) payload['phone'] = phone;
      if (rating != null) payload['rating'] = rating;
      if (reviewsCount != null) payload['reviews_count'] = reviewsCount;
      if (consultationFee != null) payload['consultation_fee'] = consultationFee;
      if (experienceYears != null) payload['experience_years'] = experienceYears;
      if (consultationModes != null) {
        payload['consultation_modes'] = consultationModes;
      }

      final response = await http.put(
        Uri.parse('${AppConfig.baseUrl}/api/doctor/profile'),
        headers: headers,
        body: json.encode(payload),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('[ApiService] updateDoctorProfile exception: $e');
      return false;
    }
  }

  static Future<Map<String, dynamic>> recommendDoctors({
    String? query,
    String? specialty,
    required double latitude,
    required double longitude,
    double? maxDistanceKm,
    String? consultationMode,
    int? maxBudget,
    String? preferredDate,
    String? preferredTime,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/doctors/recommend'),
      headers: headers,
      body: json.encode({
        if (query != null && query.isNotEmpty) 'query': query,
        if (specialty != null && specialty.isNotEmpty) 'specialty': specialty,
        'latitude': latitude,
        'longitude': longitude,
        if (maxDistanceKm != null) 'max_distance_km': maxDistanceKm,
        if (consultationMode != null) 'consultation_mode': consultationMode,
        if (maxBudget != null) 'max_budget': maxBudget,
        if (preferredDate != null) 'preferred_date': preferredDate,
        if (preferredTime != null) 'preferred_time': preferredTime,
      }),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<List<Map<String, dynamic>>> getNearbyDoctors({
    required double latitude,
    required double longitude,
    required String specialty,
    double radius = 15.0,
  }) async {
    final headers = await _getHeaders();
    final url = '${AppConfig.baseUrl}/api/doctors/nearby?'
        'latitude=$latitude&longitude=$longitude&'
        'specialty=${Uri.encodeComponent(specialty)}&radius=$radius';
    final response = await http.get(Uri.parse(url), headers: headers);
    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      return data.map((d) => d as Map<String, dynamic>).toList();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  // ── Phase 5: Symptoms & Upgraded SHAP Prediction ───────────────────────────

  static Future<List<Map<String, dynamic>>> fetchSymptoms() async {
    final response = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/symptoms'),
      headers: {'Content-Type': 'application/json'},
    );
    if (response.statusCode == 200) {
      final Map<String, dynamic> data = json.decode(response.body);
      final List<dynamic> symptoms = data['symptoms'] ?? [];
      return symptoms.map((s) => s as Map<String, dynamic>).toList();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<Map<String, dynamic>> predictDiseaseDetailed(
    List<String> symptoms, {
    int? durationDays,
    String? severity,
    int? age,
    String? sex,
    String? notes,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/predict'),
      headers: headers,
      body: json.encode({
        'symptoms': symptoms,
        if (durationDays != null) 'duration_days': durationDays,
        if (severity != null) 'severity': severity,
        if (age != null) 'age': age,
        if (sex != null) 'sex': sex,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      }),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  // ── Phase 6: Healthcare Coordinator (LangGraph) ────────────────────────────

  static Future<Map<String, dynamic>> coordinatorChat({
    required String message,
    double latitude = 28.5355,
    double longitude = 77.3910,
    int? reportId,
    List<String>? symptoms,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/coordinator/chat'),
      headers: headers,
      body: json.encode({
        'message': message,
        'latitude': latitude,
        'longitude': longitude,
        if (reportId != null) 'report_id': reportId,
        if (symptoms != null) 'symptoms': symptoms,
      }),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<Map<String, dynamic>> coordinatorApprove({
    required String approvalId,
    required bool approve,
  }) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/coordinator/approve'),
      headers: headers,
      body: json.encode({'approval_id': approvalId, 'approve': approve}),
    );
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  // ── Bookings ───────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>?> createBooking({
    required String doctorId,
    required String patientName,
    required List<String> symptoms,
    required String date,
    required String time,
    required String clinicAddress,
    String consultationMode = 'in_person',
    String? additionalNotes,
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('${AppConfig.baseUrl}/api/bookings'),
        headers: headers,
        body: json.encode({
          'doctor_id': doctorId,
          'patient_name': patientName,
          'symptoms': symptoms,
          'date': date,
          'time': time,
          'consultation_mode': consultationMode,
          'clinic_address': clinicAddress,
          'additional_notes': additionalNotes,
          'user_approved': true,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('[ApiService] createBooking exception: $e');
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> getBookings() async {
    final headers = await _getHeaders();
    final response = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/bookings'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      final List<dynamic> data = json.decode(response.body);
      return data.map((d) => d as Map<String, dynamic>).toList();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }

  static Future<Map<String, dynamic>?> updateBookingStatus(
    int bookingId,
    String status,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('${AppConfig.baseUrl}/api/bookings/$bookingId/status'),
        headers: headers,
        body: json.encode({'status': status}),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('[ApiService] updateBookingStatus exception: $e');
      return null;
    }
  }

  static Future<List<String>> getDoctorSlots(
    String doctorId,
    String date,
  ) async {
    final headers = await _getHeaders();
    final response = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/doctors/$doctorId/slots?date=$date'),
      headers: headers,
    );
    if (response.statusCode == 200) {
      final Map<String, dynamic> data = json.decode(response.body);
      final List<dynamic> slots = data['available_slots'] ?? [];
      return slots.map((s) => s.toString()).toList();
    }
    throw Exception(_extractErrorDetail(response.body, response.statusCode));
  }
}
