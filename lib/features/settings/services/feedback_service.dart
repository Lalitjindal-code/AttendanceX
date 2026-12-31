import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';

final feedbackServiceProvider = Provider((ref) => FeedbackService());

class FeedbackService {
  String? _lastUploadKey;
  String? _lastUploadUrl;
  String? _lastSubmissionKey;
  String? _lastSubmissionId;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Cloudinary Config
  static const String _cloudName = 'ygcexv3a';
  static const String _uploadPreset = 'attendify_preset';

  Future<String?> uploadImageToCloudinary(File imageFile) async {
    final length = await imageFile.length();
    if (_auth.currentUser == null || length > 5 * 1024 * 1024) {
      throw Exception('Sign in and select an image up to 5 MB.');
    }
    final stat = await imageFile.stat();
    final uploadKey =
        '${imageFile.path}|$length|${stat.modified.millisecondsSinceEpoch}';
    if (_lastUploadKey == uploadKey && _lastUploadUrl != null) {
      return _lastUploadUrl;
    }
    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$_cloudName/image/upload',
    );
    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _uploadPreset
      ..files.add(await http.MultipartFile.fromPath('file', imageFile.path));

    final response = await request.send().timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final responseData = await response.stream.bytesToString();
      final json = jsonDecode(responseData);
      final url = json['secure_url'] as String?;
      _lastUploadKey = uploadKey;
      _lastUploadUrl = url;
      return url;
    } else {
      throw Exception('Failed to upload image to Cloudinary');
    }
  }

  Future<void> submitFeedback({
    required String name,
    required String email,
    required String message,
    File? imageFile,
  }) async {
    String? imageUrl;

    if (imageFile != null) {
      imageUrl = await uploadImageToCloudinary(imageFile);
    }

    final user = _auth.currentUser;
    final submissionKey = '${user?.uid}|$name|$email|$message|$imageUrl';
    if (_lastSubmissionKey != submissionKey || _lastSubmissionId == null) {
      _lastSubmissionKey = submissionKey;
      _lastSubmissionId = _firestore.collection('feedbacks').doc().id;
    }
    await _firestore
        .collection('feedbacks')
        .doc(_lastSubmissionId)
        .set({
          'name': name,
          'email': email.isNotEmpty ? email : 'No Email Provided',
          'message': message,
          'imageUrl': imageUrl,
          'userId': user?.uid,
          'createdAt': FieldValue.serverTimestamp(),
          'status': 'new', // For admin panel tracking
        })
        .timeout(const Duration(seconds: 20));
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchAllFeedbacks() {
    return _firestore
        .collection('feedbacks')
        .snapshots(); // orderBy requires index, will sort locally instead
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getUserFeedbacks() {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();
    return _firestore
        .collection('feedbacks')
        .where('userId', isEqualTo: user.uid)
        .snapshots();
  }

  Future<void> sendChatMessage(
    String feedbackId,
    String sender,
    String text,
  ) async {
    await _firestore
        .collection('feedbacks')
        .doc(feedbackId)
        .update({
          'messages': FieldValue.arrayUnion([
            {
              'id': '${DateTime.now().microsecondsSinceEpoch}-${text.hashCode}',
              'sender': sender,
              'text': text,
              'timestamp': Timestamp.now(),
            },
          ]),
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(const Duration(seconds: 20));
  }

  Future<void> closeChatSession(String feedbackId) async {
    await _firestore.collection('feedbacks').doc(feedbackId).update({
      'isChatClosed': true,
      'status': 'resolved',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
