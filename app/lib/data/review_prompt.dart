import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';

import 'analytics.dart';

abstract class ReviewPrompt {
  Future<void> request();
}

class NoopReviewPrompt implements ReviewPrompt {
  @override
  Future<void> request() async {}
}

class InAppReviewPrompt implements ReviewPrompt {
  InAppReviewPrompt(this.analytics);
  final Analytics analytics;
  @override
  Future<void> request() async {
    final client = InAppReview.instance;
    if (await client.isAvailable()) {
      await client.requestReview();
      analytics.reviewPrompted();
    }
  }
}

final reviewPromptProvider = Provider<ReviewPrompt>(
  (ref) => NoopReviewPrompt(),
);
