import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../domain/account.dart';
import 'common.dart';

class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review, this.dishName});

  final Review review;
  final String? dishName;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  dishName == null
                      ? review.authorName
                      : '${review.authorName}, $dishName',
                  style: text.titleSmall,
                ),
              ),
              Stars(rating: review.rating),
            ],
          ),
          if (review.comment.isNotEmpty) Text(review.comment),
          if (review.reply case final reply?)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(12),
              color: Palette.mist,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.restaurantReply, style: text.titleSmall),
                  Text(reply),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
