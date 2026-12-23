/// What people can train with. The keys are those of the catalog.
const equipmentNames = <String, String>{
  'dumbbell': 'Dumbbells',
  'band': 'Resistance bands',
  'kettlebell': 'Kettlebell',
  'pullup_bar': 'Pull-up bar',
  'barbell': 'Barbell, rack and bench',
  'cable': 'Cable machine',
  'press_machine': 'Chest and shoulder machines',
  'leg_machine': 'Leg machines',
  'treadmill': 'Treadmill',
  'bike': 'Exercise bike',
  'rower': 'Rowing machine',
};

/// A usual gym has all of it.
Set<String> get gymEquipment => equipmentNames.keys.toSet();

/// "dumbbells" in the middle of a sentence.
String equipmentName(String id) =>
    (equipmentNames[id] ?? id.replaceAll('_', ' ')).toLowerCase();
