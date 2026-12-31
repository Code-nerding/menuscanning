import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/review_tile.dart';
import 'console_home_page.dart';

class ReviewsPage extends StatelessWidget {
  const ReviewsPage({
    super.key,
    required this.organization,
    required this.restaurant,
  });

  final Organization organization;
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final console = context.read<ConsoleRepository>();
    return AsyncView(
      load: () async {
        final (reviews, menu) = await (
          console.reviews(restaurant.id),
          console.menu(restaurant.id),
        ).wait;
        final names = {
          for (final category in menu)
            for (final dish in category.dishes) dish.id: dish.name,
        };
        return (reviews: reviews, dishNames: names);
      },
      builder: (context, data, reload) => data.reviews.isEmpty
          ? const EmptyView(
              message:
                  'No reviews yet. Diners can review what they were served.',
            )
          : PageBody(
              children: [
                for (final review in data.reviews) ...[
                  ReviewTile(
                    review: review,
                    dishName: data.dishNames[review.dishId],
                  ),
                  if (organization.canManage)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: () async {
                          final reply = await promptText(
                            context,
                            title: 'Reply to ${review.authorName}',
                            label: 'Reply, visible to everyone',
                            action: 'Post reply',
                            initial: review.reply ?? '',
                            maxLength: 1000,
                          );
                          if (reply == null || !context.mounted) return;
                          if (await attempt(
                            context,
                            () => console.replyToReview(review.id, reply),
                          )) {
                            await reload();
                          }
                        },
                        child: Text(
                          review.reply == null ? 'Reply' : 'Edit reply',
                        ),
                      ),
                    ),
                  const Divider(),
                ],
              ],
            ),
    );
  }
}
