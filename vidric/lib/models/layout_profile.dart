import 'custom_button_model.dart';

/// Posisi Koordinat Normalisasi untuk Elemen Kokpit Inti (0.0 s/d 1.0).
class CockpitElementPos {
  final double normalizedX; // Koordinat horizontal tengah elemen (0.0 s/d 1.0)
  final double normalizedY; // Koordinat vertikal tengah elemen (0.0 s/d 1.0)

  const CockpitElementPos({
    required this.normalizedX,
    required this.normalizedY,
  });

  Map<String, dynamic> toJson() => {
    'x': normalizedX,
    'y': normalizedY,
  };

  factory CockpitElementPos.fromJson(Map<String, dynamic> json) => CockpitElementPos(
    normalizedX: (json['x'] as num?)?.toDouble() ?? 0.0,
    normalizedY: (json['y'] as num?)?.toDouble() ?? 0.0,
  );

  CockpitElementPos copyWith({double? normalizedX, double? normalizedY}) => CockpitElementPos(
    normalizedX: normalizedX ?? this.normalizedX,
    normalizedY: normalizedY ?? this.normalizedY,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CockpitElementPos &&
          runtimeType == other.runtimeType &&
          normalizedX == other.normalizedX &&
          normalizedY == other.normalizedY;

  @override
  int get hashCode => Object.hash(normalizedX, normalizedY);
}

/// Profil Konfigurasi Tata Letak Kokpit (*Layout Profile*).
class LayoutProfile {
  final String id;
  final String name;
  final List<CustomButtonModel> buttons;
  final Map<String, CockpitElementPos> elementPositions;
  final bool snapToGrid;
  final double gridSize;

  const LayoutProfile({
    required this.id,
    required this.name,
    required this.buttons,
    this.elementPositions = const {},
    this.snapToGrid = true,
    this.gridSize = 16.0,
  });

  /// Posisi default bawaan pabrik untuk seluruh elemen kokpit.
  static Map<String, CockpitElementPos> defaultElementPositions() {
    return const {
      'steering': CockpitElementPos(normalizedX: 0.17, normalizedY: 0.50),
      'navCluster': CockpitElementPos(normalizedX: 0.50, normalizedY: 0.86),
      'shifter': CockpitElementPos(normalizedX: 0.80, normalizedY: 0.38),
      'handbrake': CockpitElementPos(normalizedX: 0.92, normalizedY: 0.38),
      'brake': CockpitElementPos(normalizedX: 0.80, normalizedY: 0.83),
      'gas': CockpitElementPos(normalizedX: 0.92, normalizedY: 0.75),
      'clutch': CockpitElementPos(normalizedX: 0.68, normalizedY: 0.83),
    };
  }

  /// Profil standar bawaan pabrik dengan preset tombol instrumen kendaraan populer.
  factory LayoutProfile.defaultProfile() {
    return LayoutProfile(
      id: 'default',
      name: 'Default Cockpit',
      snapToGrid: true,
      gridSize: 16.0,
      elementPositions: defaultElementPositions(),
      buttons: const [
        CustomButtonModel(
          id: 'btn_light',
          label: 'LIGHTS',
          vjoyButton: 12,
          triggerMode: ButtonTriggerMode.toggle,
          iconKey: 'lightbulb',
          normalizedX: 0.14,
          normalizedY: 0.22,
          colorValue: 0xFF00E5FF,
        ),
        CustomButtonModel(
          id: 'btn_hazard',
          label: 'HAZARD',
          vjoyButton: 13,
          triggerMode: ButtonTriggerMode.toggle,
          iconKey: 'warning',
          normalizedX: 0.22,
          normalizedY: 0.22,
          colorValue: 0xFFFFB300,
        ),
        CustomButtonModel(
          id: 'btn_wiper',
          label: 'WIPER',
          vjoyButton: 14,
          triggerMode: ButtonTriggerMode.toggle,
          iconKey: 'water_drop',
          normalizedX: 0.30,
          normalizedY: 0.22,
          colorValue: 0xFF00E676,
        ),
      ],
    );
  }

  LayoutProfile copyWith({
    String? id,
    String? name,
    List<CustomButtonModel>? buttons,
    Map<String, CockpitElementPos>? elementPositions,
    bool? snapToGrid,
    double? gridSize,
  }) {
    return LayoutProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      buttons: buttons ?? this.buttons,
      elementPositions: elementPositions ?? this.elementPositions,
      snapToGrid: snapToGrid ?? this.snapToGrid,
      gridSize: gridSize ?? this.gridSize,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'snapToGrid': snapToGrid,
      'gridSize': gridSize,
      'buttons': buttons.map((b) => b.toJson()).toList(),
      'elementPositions': elementPositions.map((k, v) => MapEntry(k, v.toJson())),
    };
  }

  factory LayoutProfile.fromJson(Map<String, dynamic> json) {
    final list = json['buttons'] as List<dynamic>? ?? [];
    final elementsJson = json['elementPositions'] as Map<String, dynamic>?;
    final Map<String, CockpitElementPos> positions = elementsJson != null
        ? elementsJson.map((k, v) => MapEntry(k, CockpitElementPos.fromJson(v as Map<String, dynamic>)))
        : defaultElementPositions();

    return LayoutProfile(
      id: json['id'] as String? ?? 'default',
      name: json['name'] as String? ?? 'Custom Profile',
      snapToGrid: json['snapToGrid'] as bool? ?? true,
      gridSize: (json['gridSize'] as num?)?.toDouble() ?? 16.0,
      buttons: list
          .map((b) => CustomButtonModel.fromJson(b as Map<String, dynamic>))
          .toList(),
      elementPositions: positions,
    );
  }
}
