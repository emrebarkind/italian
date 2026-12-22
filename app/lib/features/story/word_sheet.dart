import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import '../../domain/content/models.dart';

/// Bottom sheet for a tapped story word.
class WordSheet extends StatelessWidget {
  const WordSheet({
    super.key,
    required this.word,
    required this.onAddToCards,
    required this.onAskGiulia,
    this.onPlayAudio,
  });

  final Word word;
  final VoidCallback onAddToCards;
  final VoidCallback onAskGiulia;

  /// Null when the word has no recording.
  final VoidCallback? onPlayAudio;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = word.article == null
        ? word.italian
        : '${word.article} ${word.italian}';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(shown, style: text.headlineMedium)),
                if (onPlayAudio != null)
                  IconButton(
                    tooltip: 'Play pronunciation',
                    onPressed: onPlayAudio,
                    icon: const Icon(Icons.volume_up_outlined),
                  ),
              ],
            ),
            Text(
              word.ipa,
              style: text.bodyMedium?.copyWith(
                color: AppColors.ink.withValues(alpha: .7),
              ),
            ),
            const SizedBox(height: 12),
            Text(word.english, style: text.titleLarge),
            Text(
              word.partOfSpeech,
              style: text.labelMedium?.copyWith(
                fontStyle: FontStyle.italic,
                letterSpacing: .6,
              ),
            ),
            const SizedBox(height: 14),
            Text(word.exampleIt, style: text.bodyLarge),
            Text(
              word.exampleEn,
              style: text.bodyMedium?.copyWith(
                color: AppColors.ink.withValues(alpha: .7),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: onAddToCards,
                    child: const Text('Add to cards'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: onAskGiulia,
                    child: const Text('Ask Giulia'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
