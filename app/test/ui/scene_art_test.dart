import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/ui/scene_art.dart';

void main() {
  test('a scene is cast from its role and task', () {
    expect(
      sceneCharacterFor('a barista in Rome', 'Order a coffee'),
      SceneCharacter.barista,
    );
    expect(
      sceneCharacterFor('a waiter', 'Ask for the menu'),
      SceneCharacter.chef,
    );
    expect(
      sceneCharacterFor('a guide', 'Talk about a painting'),
      SceneCharacter.librarian,
    );
    expect(sceneCharacterFor('a new friend', 'Say your name'), isNull);
  });
}
