import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/custom_button_model.dart';
import '../models/layout_profile.dart';

/// Layanan Kustomisasi Tombol Dinamis (*Custom Button Box Service*).
///
/// Mengelola tombol kustom bebas, pemetaan vJoy Button 1 s/d 32,
/// mode drag-and-drop langsung di kanvas kokpit, dan penyimpanan profil layout JSON.
class CustomButtonService {
  static CustomButtonService? _instance;
  static CustomButtonService get instance =>
      _instance ??= CustomButtonService._();

  @visibleForTesting
  static void resetInstance([CustomButtonService? mockService]) {
    _instance = mockService;
  }

  CustomButtonService._() {
    _activeProfile = ValueNotifier<LayoutProfile>(
      LayoutProfile.defaultProfile(),
    );
    _allProfiles = ValueNotifier<List<LayoutProfile>>([
      LayoutProfile.defaultProfile(),
      LayoutProfile.defaultTiltProfile(),
    ]);
    _isEditMode = ValueNotifier<bool>(false);
    _activeToggleButtons = ValueNotifier<Set<int>>(<int>{});
  }

  static const String _prefKeyProfiles = 'vidric_layout_profiles_json';
  static const String _prefKeyActiveId = 'vidric_active_profile_id';
  static const String _prefKeyActiveSteerId = 'vidric_active_steer_profile_id';
  static const String _prefKeyActiveTiltId = 'vidric_active_tilt_profile_id';
  static const String _prefKeySyncButtons = 'vidric_sync_cockpit_buttons';

  late final ValueNotifier<LayoutProfile> _activeProfile;
  late final ValueNotifier<List<LayoutProfile>> _allProfiles;
  late final ValueNotifier<bool> _isEditMode;
  late final ValueNotifier<Set<int>> _activeToggleButtons;

  String _activeSteerProfileId = 'default';
  String _activeTiltProfileId = 'default_tilt';
  String _currentCockpitMode = 'steeringWheel';
  bool _syncAcrossModes = false;

  ValueListenable<LayoutProfile> get activeProfile => _activeProfile;
  ValueListenable<List<LayoutProfile>> get allProfiles => _allProfiles;
  ValueListenable<bool> get isEditMode => _isEditMode;
  ValueListenable<Set<int>> get activeToggleButtons => _activeToggleButtons;

  String get activeSteerProfileId => _activeSteerProfileId;
  String get activeTiltProfileId => _activeTiltProfileId;
  String get currentCockpitMode => _currentCockpitMode;
  bool get syncAcrossModes => _syncAcrossModes;

  LayoutProfile get current => _activeProfile.value;
  List<CustomButtonModel> get buttons => _activeProfile.value.buttons;
  bool get editMode => _isEditMode.value;

  Future<void> init({String? initialCockpitMode, bool? syncButtons}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final profilesJson = prefs.getString(_prefKeyProfiles);
      final activeId = prefs.getString(_prefKeyActiveId);
      final activeSteerId =
          prefs.getString(_prefKeyActiveSteerId) ?? activeId ?? 'default';
      final activeTiltId =
          prefs.getString(_prefKeyActiveTiltId) ?? 'default_tilt';
      final savedSync = prefs.getBool(_prefKeySyncButtons) ?? false;

      _activeSteerProfileId = activeSteerId;
      _activeTiltProfileId = activeTiltId;
      _syncAcrossModes = syncButtons ?? savedSync;
      if (initialCockpitMode != null) {
        _currentCockpitMode = initialCockpitMode;
      }

      List<LayoutProfile> loadedProfiles = [];
      if (profilesJson != null && profilesJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(profilesJson) as List<dynamic>;
        loadedProfiles = decoded
            .map((p) => LayoutProfile.fromJson(p as Map<String, dynamic>))
            .toList();
      }

      // Sinkronisasi profil default Steer
      final defaultIndex = loadedProfiles.indexWhere((p) => p.id == 'default');
      if (defaultIndex != -1) {
        final defProfile = loadedProfiles[defaultIndex];
        final hasSenL = defProfile.buttons.any((b) => b.id == 'btn_sen_l');
        final updatedButtons = List<CustomButtonModel>.from(defProfile.buttons);

        if (!hasSenL) {
          final freshDefaults = LayoutProfile.defaultProfile().buttons;
          for (final defBtn in freshDefaults) {
            if (!updatedButtons.any((b) => b.id == defBtn.id)) {
              updatedButtons.add(defBtn);
            }
          }
        } else {
          // Migrasikan vJoyButton tombol sein agar tidak bentrok dengan gamepad (Y=4, LB=5)
          for (int i = 0; i < updatedButtons.length; i++) {
            final b = updatedButtons[i];
            if (b.id == 'btn_sen_l' && b.vjoyButton == 4) {
              updatedButtons[i] = b.copyWith(vjoyButton: 15);
            } else if (b.id == 'btn_sen_r' && b.vjoyButton == 5) {
              updatedButtons[i] = b.copyWith(vjoyButton: 16);
            }
          }
        }
        // Pastikan elemen dpad dan cameraJoystick ada di elementPositions
        final Map<String, CockpitElementPos> updatedPositions = Map.from(
          defProfile.elementPositions,
        );
        if (!updatedPositions.containsKey('dpad')) {
          updatedPositions['dpad'] =
              LayoutProfile.defaultElementPositions()['dpad']!;
        }
        if (!updatedPositions.containsKey('cameraJoystick')) {
          updatedPositions['cameraJoystick'] =
              LayoutProfile.defaultElementPositions()['cameraJoystick']!;
        }

        loadedProfiles[defaultIndex] = defProfile.copyWith(
          buttons: updatedButtons,
          elementPositions: updatedPositions,
        );
      } else {
        loadedProfiles.insert(0, LayoutProfile.defaultProfile());
      }

      // Sinkronisasi profil default Tilt
      final defaultTiltIndex = loadedProfiles.indexWhere(
        (p) => p.id == 'default_tilt',
      );
      if (defaultTiltIndex != -1) {
        final tiltProfile = loadedProfiles[defaultTiltIndex];
        final updatedButtons = List<CustomButtonModel>.from(
          tiltProfile.buttons,
        );
        for (int i = 0; i < updatedButtons.length; i++) {
          final b = updatedButtons[i];
          if (b.id == 'btn_sen_l' && b.vjoyButton == 4) {
            updatedButtons[i] = b.copyWith(vjoyButton: 15);
          } else if (b.id == 'btn_sen_r' && b.vjoyButton == 5) {
            updatedButtons[i] = b.copyWith(vjoyButton: 16);
          }
        }
        final Map<String, CockpitElementPos> tiltPositions = Map.from(
          tiltProfile.elementPositions,
        );
        final defTilt = LayoutProfile.defaultTiltElementPositions();
        for (final entry in defTilt.entries) {
          if (!tiltPositions.containsKey(entry.key)) {
            tiltPositions[entry.key] = entry.value;
          }
        }

        loadedProfiles[defaultTiltIndex] = tiltProfile.copyWith(
          buttons: updatedButtons,
          elementPositions: tiltPositions,
        );
      } else {
        loadedProfiles.add(LayoutProfile.defaultTiltProfile());
      }

      _allProfiles.value = loadedProfiles;

      final targetId = _syncAcrossModes
          ? _activeSteerProfileId
          : (_currentCockpitMode == 'tilt'
                ? _activeTiltProfileId
                : _activeSteerProfileId);

      final match = loadedProfiles.firstWhere(
        (p) => p.id == targetId,
        orElse: () => loadedProfiles.first,
      );
      _activeProfile.value = match;
      return;
    } catch (e) {
      debugPrint('CustomButtonService: Gagal memuat profil: $e');
    }

    // Default Fallback
    final def = LayoutProfile.defaultProfile();
    final defTilt = LayoutProfile.defaultTiltProfile();
    _allProfiles.value = [def, defTilt];
    _activeProfile.value = def;
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        _allProfiles.value.map((p) => p.toJson()).toList(),
      );
      await prefs.setString(_prefKeyProfiles, encoded);
      await prefs.setString(_prefKeyActiveId, _activeProfile.value.id);
      await prefs.setString(_prefKeyActiveSteerId, _activeSteerProfileId);
      await prefs.setString(_prefKeyActiveTiltId, _activeTiltProfileId);
      await prefs.setBool(_prefKeySyncButtons, _syncAcrossModes);
    } catch (e) {
      debugPrint('CustomButtonService: Gagal menyimpan profil: $e');
    }
  }

  void toggleEditMode([bool? force]) {
    _isEditMode.value = force ?? !_isEditMode.value;
  }

  void setSnapToGrid(bool enabled) {
    final updated = current.copyWith(snapToGrid: enabled);
    _updateActiveProfile(updated);
  }

  Future<void> addButton(CustomButtonModel button) async {
    final updatedList = List<CustomButtonModel>.from(current.buttons)
      ..add(button);
    final updatedProfile = current.copyWith(buttons: updatedList);
    _updateActiveProfile(updatedProfile);
    await _persist();
  }

  Future<void> updateButton(CustomButtonModel updated) async {
    final index = current.buttons.indexWhere((b) => b.id == updated.id);
    if (index != -1) {
      final updatedList = List<CustomButtonModel>.from(current.buttons);
      updatedList[index] = updated;
      final updatedProfile = current.copyWith(buttons: updatedList);
      _updateActiveProfile(updatedProfile);
      await _persist();
    }
  }

  Future<void> updateElementPosition(
    String elementKey,
    CockpitElementPos pos,
  ) async {
    final updatedMap = Map<String, CockpitElementPos>.from(
      current.elementPositions,
    );
    updatedMap[elementKey] = pos;
    final updatedProfile = current.copyWith(elementPositions: updatedMap);
    _updateActiveProfile(updatedProfile);
    await _persist();
  }

  Future<void> updateElementScale(String elementKey, double scale) async {
    final defaultPos = _currentCockpitMode == 'tilt'
        ? (LayoutProfile.defaultTiltElementPositions()[elementKey] ??
            LayoutProfile.defaultElementPositions()[elementKey])
        : LayoutProfile.defaultElementPositions()[elementKey];
    final currentPos = current.elementPositions[elementKey] ??
        defaultPos ??
        const CockpitElementPos(normalizedX: 0.5, normalizedY: 0.5);
    final clampedScale = double.parse(scale.clamp(0.5, 2.0).toStringAsFixed(1));
    await updateElementPosition(elementKey, currentPos.copyWith(scale: clampedScale));
  }

  Future<void> resetElementPositions() async {
    final defPositions = _currentCockpitMode == 'tilt'
        ? LayoutProfile.defaultTiltElementPositions()
        : LayoutProfile.defaultElementPositions();
    final updatedProfile = current.copyWith(
      elementPositions: defPositions,
    );
    _updateActiveProfile(updatedProfile);
    await _persist();
  }

  Future<void> updateButtonPosition(
    String id,
    double normalizedX,
    double normalizedY,
  ) async {
    final index = current.buttons.indexWhere((b) => b.id == id);
    if (index != -1) {
      final currentBtn = current.buttons[index];
      final updatedBtn = currentBtn.copyWith(
        normalizedX: normalizedX.clamp(0.0, 1.0),
        normalizedY: normalizedY.clamp(0.0, 1.0),
      );
      final updatedList = List<CustomButtonModel>.from(current.buttons);
      updatedList[index] = updatedBtn;
      final updatedProfile = current.copyWith(buttons: updatedList);
      _updateActiveProfile(updatedProfile);
      await _persist();
    }
  }

  Future<void> deleteButton(String id) async {
    final btn = current.buttons.firstWhere(
      (b) => b.id == id,
      orElse: () => current.buttons.first,
    );
    _activeToggleButtons.value = Set<int>.from(_activeToggleButtons.value)
      ..remove(btn.vjoyButton);

    final updatedList = current.buttons.where((b) => b.id != id).toList();
    final updatedProfile = current.copyWith(buttons: updatedList);
    _updateActiveProfile(updatedProfile);
    await _persist();
  }

  /// Mengubah status toggle tombol. Jika tombol yang ditekan adalah Sen Kiri atau Sen Kanan,
  /// tombol sen pasangannya akan otomatis dimatikan (mutual cancellation / exclusive).
  /// Mengembalikan daftar vJoyButton yang dinonaktifkan secara otomatis.
  List<int> toggleButtonState(int vjoyButton) {
    final currentSet = Set<int>.from(_activeToggleButtons.value);
    final List<int> autoDeactivated = [];

    if (currentSet.contains(vjoyButton)) {
      currentSet.remove(vjoyButton);
    } else {
      currentSet.add(vjoyButton);

      // Periksa apakah tombol ini merupakan tombol Sen Kiri atau Sen Kanan
      final isSenL =
          vjoyButton == 15 ||
          current.buttons.any(
            (b) =>
                b.vjoyButton == vjoyButton &&
                (b.id == 'btn_sen_l' ||
                    b.label == 'SEN-L' ||
                    b.label == 'SEN KIRI'),
          );
      final isSenR =
          vjoyButton == 16 ||
          current.buttons.any(
            (b) =>
                b.vjoyButton == vjoyButton &&
                (b.id == 'btn_sen_r' ||
                    b.label == 'SEN-R' ||
                    b.label == 'SEN KANAN'),
          );

      if (isSenL) {
        // Matikan semua tombol Sen Kanan yang sedang aktif
        final senRButtons = current.buttons
            .where(
              (b) =>
                  b.vjoyButton == 16 ||
                  b.id == 'btn_sen_r' ||
                  b.label == 'SEN-R' ||
                  b.label == 'SEN KANAN',
            )
            .map((b) => b.vjoyButton)
            .toSet();
        senRButtons.add(16);

        for (final rBtn in senRButtons) {
          if (currentSet.contains(rBtn)) {
            currentSet.remove(rBtn);
            autoDeactivated.add(rBtn);
          }
        }
      } else if (isSenR) {
        // Matikan semua tombol Sen Kiri yang sedang aktif
        final senLButtons = current.buttons
            .where(
              (b) =>
                  b.vjoyButton == 15 ||
                  b.id == 'btn_sen_l' ||
                  b.label == 'SEN-L' ||
                  b.label == 'SEN KIRI',
            )
            .map((b) => b.vjoyButton)
            .toSet();
        senLButtons.add(15);

        for (final lBtn in senLButtons) {
          if (currentSet.contains(lBtn)) {
            currentSet.remove(lBtn);
            autoDeactivated.add(lBtn);
          }
        }
      }
    }
    _activeToggleButtons.value = currentSet;
    return autoDeactivated;
  }

  bool isButtonToggled(int vjoyButton) {
    return _activeToggleButtons.value.contains(vjoyButton);
  }

  void clearToggledButtons() {
    _activeToggleButtons.value = <int>{};
  }

  /// Mengubah mode kendali kokpit dan memperbarui profil tombol kustom sesuai mode aktif.
  ///
  /// Jika [syncEnabled] bernilai true, profil layout yang sama akan dipertahankan.
  /// Jika [syncEnabled] bernilai false, profil layout akan berganti mengikuti state
  /// masing-masing mode (Steer Profile vs Tilt Profile), dan toggle tombol dibersihkan.
  void onCockpitModeChanged(String newMode, {required bool syncEnabled}) {
    _syncAcrossModes = syncEnabled;
    if (_currentCockpitMode == newMode && !syncEnabled) {
      return;
    }

    if (syncEnabled) {
      _currentCockpitMode = newMode;
      _persist();
      return;
    }

    // Simpan ID profil aktif untuk mode sebelumnya
    if (_currentCockpitMode == 'tilt') {
      _activeTiltProfileId = _activeProfile.value.id;
    } else {
      _activeSteerProfileId = _activeProfile.value.id;
    }

    _currentCockpitMode = newMode;
    final targetId = newMode == 'tilt'
        ? _activeTiltProfileId
        : _activeSteerProfileId;

    final match = _allProfiles.value.firstWhere(
      (p) => p.id == targetId,
      orElse: () => newMode == 'tilt'
          ? (_allProfiles.value.firstWhere(
              (p) => p.id == 'default_tilt',
              orElse: () => LayoutProfile.defaultTiltProfile(),
            ))
          : (_allProfiles.value.firstWhere(
              (p) => p.id == 'default',
              orElse: () => LayoutProfile.defaultProfile(),
            )),
    );

    if (!_allProfiles.value.any((p) => p.id == match.id)) {
      _allProfiles.value = List<LayoutProfile>.from(_allProfiles.value)
        ..add(match);
    }

    _activeProfile.value = match;
    _activeToggleButtons.value = <int>{};
    _persist();
  }

  /// Mengatur preferensi sinkronisasi tombol kustom antara Steer Mode dan Tilt Mode.
  Future<void> setSyncMode(bool enabled) async {
    _syncAcrossModes = enabled;
    if (enabled) {
      _activeSteerProfileId = _activeProfile.value.id;
      _activeTiltProfileId = _activeProfile.value.id;
    } else {
      if (_currentCockpitMode == 'tilt') {
        _activeTiltProfileId = _activeProfile.value.id;
        if (_activeSteerProfileId == _activeTiltProfileId) {
          _activeSteerProfileId = 'default';
        }
      } else {
        _activeSteerProfileId = _activeProfile.value.id;
        if (_activeTiltProfileId == _activeSteerProfileId) {
          _activeTiltProfileId = 'default_tilt';
        }
      }
    }
    await _persist();
  }

  /// Menyalin susunan tombol kustom dan posisi elemen dari satu mode ke mode lainnya.
  Future<void> copyLayoutBetweenModes({
    required String fromMode,
    required String toMode,
  }) async {
    final sourceId = fromMode == 'tilt'
        ? _activeTiltProfileId
        : _activeSteerProfileId;
    final targetId = toMode == 'tilt'
        ? _activeTiltProfileId
        : _activeSteerProfileId;

    final sourceProfile = _allProfiles.value.firstWhere(
      (p) => p.id == sourceId,
      orElse: () => current,
    );

    final targetIndex = _allProfiles.value.indexWhere((p) => p.id == targetId);
    if (targetIndex != -1) {
      final updatedPositions = Map<String, CockpitElementPos>.from(
        sourceProfile.elementPositions,
      );
      if (toMode == 'tilt' && !updatedPositions.containsKey('horizon')) {
        updatedPositions['horizon'] =
            LayoutProfile.defaultTiltElementPositions()['horizon']!;
      }
      if (toMode == 'steeringWheel' &&
          !updatedPositions.containsKey('steering')) {
        updatedPositions['steering'] =
            LayoutProfile.defaultElementPositions()['steering']!;
      }

      final updatedTarget = _allProfiles.value[targetIndex].copyWith(
        buttons: sourceProfile.buttons.map((b) => b.copyWith()).toList(),
        elementPositions: updatedPositions,
        snapToGrid: sourceProfile.snapToGrid,
        gridSize: sourceProfile.gridSize,
      );
      final updatedList = List<LayoutProfile>.from(_allProfiles.value);
      updatedList[targetIndex] = updatedTarget;
      _allProfiles.value = updatedList;

      if (_currentCockpitMode == toMode) {
        _activeProfile.value = updatedTarget;
      }
      await _persist();
    }
  }

  Future<void> resetToDefaultProfile() async {
    final def = _currentCockpitMode == 'tilt'
        ? LayoutProfile.defaultTiltProfile()
        : LayoutProfile.defaultProfile();
    _updateActiveProfile(def);
    await _persist();
  }

  Future<void> switchProfile(String profileId) async {
    final match = _allProfiles.value.firstWhere(
      (p) => p.id == profileId,
      orElse: () => _allProfiles.value.first,
    );
    _activeProfile.value = match;
    _activeToggleButtons.value = <int>{};

    if (_syncAcrossModes) {
      _activeSteerProfileId = profileId;
      _activeTiltProfileId = profileId;
    } else {
      if (_currentCockpitMode == 'tilt') {
        _activeTiltProfileId = profileId;
      } else {
        _activeSteerProfileId = profileId;
      }
    }
    await _persist();
  }

  Future<void> createProfile(String name) async {
    final newId = 'profile_${DateTime.now().millisecondsSinceEpoch}';
    final newProfile = LayoutProfile(
      id: newId,
      name: name.trim().isEmpty ? 'Profil Kustom' : name.trim(),
      buttons: List<CustomButtonModel>.from(current.buttons),
      snapToGrid: current.snapToGrid,
      gridSize: current.gridSize,
    );

    final updatedProfiles = List<LayoutProfile>.from(_allProfiles.value)
      ..add(newProfile);
    _allProfiles.value = updatedProfiles;
    _activeProfile.value = newProfile;
    await _persist();
  }

  Future<void> deleteProfile(String profileId) async {
    if (profileId == 'default' ||
        profileId == 'default_tilt' ||
        _allProfiles.value.length <= 1) {
      return; // Profil bawaan standar tidak boleh dihapus
    }

    final updatedProfiles = _allProfiles.value
        .where((p) => p.id != profileId)
        .toList();
    _allProfiles.value = updatedProfiles;
    _activeProfile.value = updatedProfiles.first;
    await _persist();
  }

  void _updateActiveProfile(LayoutProfile updated) {
    _activeProfile.value = updated;
    final index = _allProfiles.value.indexWhere((p) => p.id == updated.id);
    if (index != -1) {
      final list = List<LayoutProfile>.from(_allProfiles.value);
      list[index] = updated;
      _allProfiles.value = list;
    }
  }
}
