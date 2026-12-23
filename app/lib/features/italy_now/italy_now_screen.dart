import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/italy_now/phrasebook.dart';
import '../../domain/user/trip_countdown.dart';
import 'show_to_local_card.dart';

/// "In Italy Now": the bundled survival phrasebook and cultural tips.
/// Fully offline. The city selection is screen state only; it never
/// changes the saved trip.
class ItalyNowScreen extends ConsumerStatefulWidget {
  const ItalyNowScreen({super.key, this.initialCity});

  /// From `/italy-now?city=`; wins over the trip cities.
  final String? initialCity;

  @override
  ConsumerState<ItalyNowScreen> createState() => _ItalyNowScreenState();
}

class _ItalyNowScreenState extends ConsumerState<ItalyNowScreen> {
  final _search = TextEditingController();
  final _cities = <String>{};
  bool _seeded = false;
  PhraseCategory? _category;

  @override
  void initState() {
    super.initState();
    final city = widget.initialCity;
    if (city != null && tripCityNames.containsKey(city)) {
      _cities.add(city);
      _seeded = true;
    }
  }

  @override
  void didUpdateWidget(ItalyNowScreen old) {
    super.didUpdateWidget(old);
    final city = widget.initialCity;
    if (city != old.initialCity && tripCityNames.containsKey(city)) {
      _cities
        ..clear()
        ..add(city!);
      _seeded = true;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Pre-selects the trip cities once, unless the learner already chose.
  void _seedFromProfile() {
    if (_seeded) return;
    final profile = ref.read(profileProvider).value;
    if (profile == null) return;
    _seeded = true;
    _cities.addAll(profile.tripCities.where(tripCityNames.containsKey));
  }

  Future<void> _copy(SurvivalPhrase p) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: p.italian));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Copied')));
  }

  void _show(SurvivalPhrase p) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ShowToLocalCard(italian: p.italian, english: p.english),
    ),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (_, _) => setState(_seedFromProfile));
    _seedFromProfile();
    final book = ref.watch(phrasebookProvider);
    return Scaffold(
      key: const ValueKey('screen-italy-now'),
      appBar: AppBar(title: const Text('In Italy Now')),
      body: book.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text("Can't open the phrasebook.")),
        data: _content,
      ),
    );
  }

  Widget _content(Phrasebook book) {
    final text = Theme.of(context).textTheme;
    final phrases = filterPhrases(
      phrases: book.phrases,
      query: _search.text,
      category: _category,
      cities: _cities,
    );
    final tips = filterTips(tips: book.tips, cities: _cities);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        TextField(
          key: const ValueKey('italy-now-search'),
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search phrases',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in tripCityNames.entries)
              FilterChip(
                key: ValueKey('city-${e.key}'),
                label: Text(e.value),
                selected: _cities.contains(e.key),
                onSelected: (on) => setState(() {
                  _seeded = true;
                  on ? _cities.add(e.key) : _cities.remove(e.key);
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              key: const ValueKey('category-all'),
              label: const Text('All'),
              selected: _category == null,
              onSelected: (_) => setState(() => _category = null),
            ),
            for (final c in PhraseCategory.values)
              ChoiceChip(
                key: ValueKey('category-${c.id}'),
                label: Text(c.label),
                selected: _category == c,
                onSelected: (_) => setState(() => _category = c),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (phrases.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('No phrases match.'),
          ),
        for (final p in phrases)
          ListTile(
            key: ValueKey('phrase-${p.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(p.italian),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.phonetic,
                  style: const TextStyle(fontStyle: FontStyle.italic),
                ),
                Text(p.english),
              ],
            ),
            onTap: () => _copy(p),
            trailing: IconButton(
              tooltip: 'Show to local',
              icon: const Icon(Icons.open_in_full),
              onPressed: () => _show(p),
            ),
          ),
        const SizedBox(height: 16),
        Text('Cultural tips', style: text.titleLarge),
        for (final t in tips)
          ListTile(
            key: ValueKey('tip-${t.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(t.title),
            subtitle: Text(t.body),
          ),
      ],
    );
  }
}
