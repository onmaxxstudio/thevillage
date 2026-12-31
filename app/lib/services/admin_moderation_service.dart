import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

class AdminModerationService {
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  Stream<QuerySnapshot<Map<String, dynamic>>> watchPosts() {
    return _firestore
        .collection('village_posts')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReports() {
    return _firestore
        .collection('reports')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots();
  }

  Future<void> deletePost(String postId) async {
    final batch = _firestore.batch();
    batch.delete(_firestore.collection('village_posts').doc(postId));
    batch.delete(_firestore.collection('village_post_owners').doc(postId));
    await batch.commit();
  }

  Future<bool> deleteReportedTarget({
    required String targetType,
    required String targetId,
  }) async {
    if (targetType == 'life_experience') {
      await FirebaseFunctions.instanceFor(region: 'us-east1').httpsCallable('lifeExperience').call({
        'action': 'remove', 'id': targetId, 'note': 'Removed following a moderation report.',
      });
      return true;
    }
    if (targetType == 'post') {
      await deletePost(targetId);
      return true;
    }
    if (targetType == 'reply') {
      final query = _firestore
          .collection('village_posts')
          .orderBy('createdAt', descending: true)
          .limit(200);
      QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
      while (true) {
        final page = await (cursor == null
                ? query
                : query.startAfterDocument(cursor))
            .get();
        for (final post in page.docs) {
          final replies = post.data()['replies'] as List? ?? const [];
          if (!replies.any((item) =>
              item is Map && (item['id'] ?? '').toString() == targetId)) {
            continue;
          }
          // Read again in a transaction so concurrent replies and support
          // are not lost when the moderator removes the reported reply.
          final removed = await _firestore.runTransaction<bool>((transaction) async {
            final latest = await transaction.get(post.reference);
            if (!latest.exists) return false;
            final values = List<dynamic>.from(
                latest.data()?['replies'] as List? ?? const []);
            final index = values.indexWhere((item) =>
                item is Map && (item['id'] ?? '').toString() == targetId);
            if (index < 0) return false;
            values.removeAt(index);
            transaction.update(post.reference, {
              'replies': values,
              'replyMutationIndex': index,
            });
            return true;
          });
          if (removed) return true;
        }
        if (page.docs.length < 200) break;
        cursor = page.docs.last;
      }
    }
    return false;
  }

  Future<void> setReportStatus(String reportId, String status) async {
    await _firestore.collection('reports').doc(reportId).update({
      'status': status,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
    });
  }
}

