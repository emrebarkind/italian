import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/ui/scene_art.dart';

void main() {
  test('each unit has its own character, in course order', () {
    expect(sceneCharacterForRegion('rome'), SceneCharacter.paolo);
    expect(sceneCharacterForRegion('tuscany'), SceneCharacter.giulia);
    expect(sceneCharacterForRegion('naples'), SceneCharacter.enzo);
    expect(sceneCharacterForRegion('milan'), SceneCharacter.matteo);
    expect(SceneCharacter.paolo.name, 'Signor Paolo');
  });

  test('a unit without a cast character has none', () {
    expect(sceneCharacterForRegion('venice'), isNull);
    expect(sceneCharacterForRegion('nowhere'), isNull);
  });
}
