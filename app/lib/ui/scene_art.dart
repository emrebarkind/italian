/// The cast: 3D characters Gatto plays opposite in a scene. Each is a full
/// picture of the character in their place.
enum SceneCharacter {
  barista('assets/characters/barista.jpg', 'the barista'),
  chef('assets/characters/chef.jpg', 'the chef'),
  librarian('assets/characters/librarian.jpg', 'the bookseller'),
  designer('assets/characters/designer.jpg', 'the designer');

  const SceneCharacter(this.art, this.label);

  final String art;

  /// How the character is named in a sentence: "with the barista".
  final String label;
}

const _cues = <SceneCharacter, List<String>>{
  SceneCharacter.barista: ['barista', 'bar ', 'caff', 'coffee', 'espresso'],
  SceneCharacter.chef: [
    'chef',
    'cook',
    'waiter',
    'restaurant',
    'trattoria',
    'pasta',
    'pizza',
    'menu',
    'kitchen',
  ],
  SceneCharacter.librarian: [
    'book',
    'librar',
    'museum',
    'painting',
    'art ',
    'gallery',
  ],
  SceneCharacter.designer: [
    'design',
    'studio',
    'architect',
    'office',
    'furniture',
    'colleague',
  ],
};

/// The character a scene is played with, read from its role and task; null
/// when none of the cast fits (then the scene is simply with Gatto).
SceneCharacter? sceneCharacterFor(String role, String task) {
  final text = '$role $task '.toLowerCase();
  for (final entry in _cues.entries) {
    if (entry.value.any(text.contains)) return entry.key;
  }
  return null;
}
