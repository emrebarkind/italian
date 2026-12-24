/// The cast: the people the learner meets, one per unit, in the order the
/// course moves through Italy. Gatto is the guide in every unit; the cast
/// are who you talk to there.
enum SceneCharacter {
  /// Rome, where onboarding and the course begin.
  paolo(
    name: 'Signor Paolo',
    role: 'a warm barista at his morning bar',
    art: 'assets/characters/barista.jpg',
    regionId: 'rome',
  ),

  /// Florence.
  giulia(
    name: 'Giulia',
    role: 'a bookshop and gallery owner',
    art: 'assets/characters/librarian.jpg',
    regionId: 'tuscany',
  ),

  /// Naples.
  enzo(
    name: 'Enzo',
    role: 'a big-hearted trattoria chef',
    art: 'assets/characters/chef.jpg',
    regionId: 'naples',
  ),

  /// Milan.
  matteo(
    name: 'Matteo',
    role: 'a modern designer',
    art: 'assets/characters/designer.jpg',
    regionId: 'milan',
  );

  const SceneCharacter({
    required this.name,
    required this.role,
    required this.art,
    required this.regionId,
  });

  final String name;

  /// Who they are, to finish "Signor Paolo, …".
  final String role;
  final String art;

  /// The unit (region) this character belongs to.
  final String regionId;
}

/// The character of a unit; null for units whose character is not cast yet.
SceneCharacter? sceneCharacterForRegion(String regionId) {
  for (final c in SceneCharacter.values) {
    if (c.regionId == regionId) return c;
  }
  return null;
}
