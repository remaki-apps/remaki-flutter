import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/string_utils.dart';
import 'network_provider.dart';

class AppProvider with ChangeNotifier {
  List<Room> rooms = [];
  List<Tenant> tenants = [];
  List<Payment> payments = [];

  // Admin/PG identity — fetched from backend, replaces hardcoded strings
  String pgName = '';
  String adminName = '';
  String pgAddress = '';
  List<PropertyItem> properties = [];
  String? selectedPropertyId;
  double platformFee = 9.0;
  bool isLoading = true;
  String? lastSyncError;
  bool isNavBarHidden = false;

  static const int paymentsPageSize = 50;
  bool hasMorePayments = false;
  bool isLoadingMorePayments = false;
  int _paymentsOffset = 0;
  Timer? _saveDebounceTimer;

  void setNavBarHidden(bool hidden) {
    if (isNavBarHidden != hidden) {
      isNavBarHidden = hidden;
      notifyListeners();
    }
  }

  static const String _roomsKey = 'sunshine_pg_rooms';
  static const String _tenantsKey = 'sunshine_pg_tenants';
  static const String _paymentsKey = 'sunshine_pg_payments';
  static const String _pgNameKey = 'sunshine_pg_name';
  static const String _adminNameKey = 'sunshine_pg_admin_name';
  static const String _pgAddressKey = 'sunshine_pg_address';
  static const String _propertiesKey = 'sunshine_pg_properties';
  static const String _selectedPropertyIdKey = 'sunshine_pg_selected_property_id';

  AppProvider({bool autoLoad = true}) {
    loadFromStorage();
    NetworkProvider.instance.addRestoredListener(() {
      if (ApiService.isLoggedIn && ApiService.role == 'ADMIN') {
        loadFromAPI(showLoading: false);
      }
    });
    if (autoLoad && ApiService.isLoggedIn && ApiService.role == 'ADMIN') {
      loadFromAPI();
    } else {
      isLoading = false;
    }
  }

  void prepareForLogin() {
    isLoading = true;
    pgName = '';
    adminName = '';
    pgAddress = '';
    rooms = [];
    tenants = [];
    payments = [];
    properties = [];
    selectedPropertyId = null;
    lastSyncError = null;
    notifyListeners();
  }

  void selectProperty(String? propertyId) {
    final previousPropertyId = selectedPropertyId;
    if (properties.isNotEmpty) {
      if (propertyId == null || propertyId == 'ALL' || !properties.any((p) => p.id == propertyId)) {
        selectedPropertyId = properties.first.id;
      } else {
        selectedPropertyId = propertyId;
      }
      final currentProp = properties.firstWhere(
        (p) => p.id == selectedPropertyId,
        orElse: () => properties.first,
      );
      pgName = currentProp.name;
      platformFee = currentProp.platformFee;
      final parts = [currentProp.address, currentProp.city, currentProp.state]
          .where((s) => s.trim().isNotEmpty)
          .toList();
      pgAddress = parts.isNotEmpty ? parts.join(', ') : currentProp.address;
    } else {
      selectedPropertyId = propertyId;
    }
    saveToStorage();
    notifyListeners();
    if (selectedPropertyId != previousPropertyId &&
        ApiService.isLoggedIn &&
        ApiService.role == 'ADMIN') {
      _paymentsOffset = 0;
      hasMorePayments = false;
      loadFromAPI(showLoading: false);
    }
  }

  Future<void>? _activeLoadFuture;

  Future<void> loadFromAPI({bool showLoading = true}) async {
    if (!ApiService.isLoggedIn || ApiService.role != 'ADMIN') {
      isLoading = false;
      if (ApiService.role == 'ADMIN') {
        await loadFromStorage();
      }
      return;
    }
    if (_activeLoadFuture != null) {
      return _activeLoadFuture!;
    }
    _activeLoadFuture = _performLoadFromAPI(showLoading: showLoading);
    try {
      await _activeLoadFuture;
    } finally {
      _activeLoadFuture = null;
    }
  }

  Future<void> _performLoadFromAPI({bool showLoading = true}) async {
    if (!ApiService.isLoggedIn || ApiService.role != 'ADMIN') {
      isLoading = false;
      return;
    }
    final bool hasData = rooms.isNotEmpty || tenants.isNotEmpty;
    if (showLoading && !isLoading && !hasData) {
      isLoading = true;
      try {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          notifyListeners();
        });
      } catch (_) {
        notifyListeners();
      }
    }
    lastSyncError = null;
    try {
      Map<String, dynamic>? adminData;
      String? scopedPropertyId = effectivePropertyId;

      if (scopedPropertyId == null) {
        adminData = await ApiService.fetchAdminProfile();
        if (adminData != null) {
          final rawProps = (adminData['properties'] as List<dynamic>?) ?? [];
          final parsedProps = rawProps
              .whereType<Map<String, dynamic>>()
              .map((p) => PropertyItem.fromJson(p))
              .toList();
          if (parsedProps.isNotEmpty) {
            properties = parsedProps;
            selectedPropertyId = properties.first.id;
            scopedPropertyId = selectedPropertyId;
          }
        }
      }

      // Fetch admin profile (if not already fetched), tenants, rooms, and payments concurrently
      final adminProfileFuture = adminData != null
          ? Future<Map<String, dynamic>?>.value(adminData)
          : ApiService.fetchAdminProfile();
      final tenantsFuture = ApiService.fetchTenants(propertyId: scopedPropertyId);
      final roomsFuture = ApiService.fetchRooms(propertyId: scopedPropertyId);
      final paymentsFuture = ApiService.fetchPayments(
        propertyId: scopedPropertyId,
        limit: paymentsPageSize,
        offset: 0,
      );

      final results = await Future.wait([
        adminProfileFuture,
        tenantsFuture,
        roomsFuture,
        paymentsFuture,
      ]);

      adminData = results[0] as Map<String, dynamic>?;
      final tenantsData = results[1] as List<dynamic>;
      final roomsData = results[2] as List<dynamic>;
      final paymentsData = results[3] as List<dynamic>;

      if (adminData != null) {
        adminName = adminData['adminName'] ?? adminData['name'] ?? '';
        platformFee = (adminData['platformFee'] as num?)?.toDouble() ?? 9.0;

        final rawProps = (adminData['properties'] as List<dynamic>?) ?? [];
        properties = rawProps
            .whereType<Map<String, dynamic>>()
            .map((p) => PropertyItem.fromJson(p))
            .toList();

        if (properties.isNotEmpty) {
          if (selectedPropertyId == null || selectedPropertyId == 'ALL' || !properties.any((p) => p.id == selectedPropertyId)) {
            selectedPropertyId = properties.first.id;
          }
          final currentProp = properties.firstWhere(
            (p) => p.id == selectedPropertyId,
            orElse: () => properties.first,
          );
          pgName = currentProp.name;
          platformFee = currentProp.platformFee;
          final parts = [currentProp.address, currentProp.city, currentProp.state]
              .where((s) => s.trim().isNotEmpty)
              .toList();
          pgAddress = parts.isNotEmpty ? parts.join(', ') : currentProp.address;
        } else {
          pgName = adminData['pgName'] ?? adminData['name'] ?? '';
          pgAddress = adminData['pgAddress'] ?? '';
        }
      }
      
      rooms = _parseRoomMaps(roomsData);
      tenants = _parseTenantMaps(tenantsData);
      payments = _parsePaymentMaps(paymentsData);
      _paymentsOffset = paymentsData.length;
      hasMorePayments = paymentsData.length >= paymentsPageSize;
      _syncBedOccupancy();

      await saveToStorage();
      lastSyncError = null;
    } catch (e) {
      debugPrint('Error loading from API: $e');
      lastSyncError = ApiService.cleanErrorMessage(e);
      final errLower = e.toString().toLowerCase();
      final bool isAuthOrUserFailure = errLower.contains('unauthorized') ||
          errLower.contains('unauthenticated') ||
          errLower.contains('invalid token') ||
          errLower.contains('jwt expired') ||
          (errLower.contains('user not found') && !errLower.contains('room')) ||
          !ApiService.isLoggedIn;

      if (isAuthOrUserFailure) {
        debugPrint('[AppProvider] User or auth session invalid/deleted. Logging out and clearing data.');
        await ApiService.clearAuthToken();
        reset();
        return;
      }

      final lower = lastSyncError?.toLowerCase() ?? '';
      if (lower.contains('internet') ||
          lower.contains('network') ||
          lower.contains('connect') ||
          lower.contains('socket') ||
          lower.contains('unreachable')) {
        NetworkProvider.instance.setOffline(true);
      }
      if (ApiService.isLoggedIn) {
        await loadFromStorage();
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  List<Room> _parseRoomMaps(List<dynamic> roomsData) {
    final parsed = roomsData.whereType<Map<String, dynamic>>().map((e) {
      final rawBeds = (e['beds'] as List<dynamic>?) ?? [];
      final rawRoomType = (e['roomType']?.toString() ?? 'NON_AC').toUpperCase();
      final bedList = rawBeds.whereType<Map<String, dynamic>>().map((b) => Bed(
        id: b['id']?.toString() ?? '',
        name: b['bedLabel']?.toString() ?? 'Bed',
        isAvailable: b['status'] == 'AVAILABLE' || b['status'] == 'VACANT',
      )).toList();
      final cap = e['beds'] != null ? bedList.length : ((e['capacity'] as num?)?.toInt() ?? rawBeds.length);
      return Room(
        id: e['id']?.toString() ?? '',
        propertyId: e['propertyId']?.toString() ?? '',
        number: e['roomNumber']?.toString() ?? '',
        floor: e['floorNumber']?.toString() ?? 'Ground Floor',
        capacity: cap,
        roomType: rawRoomType == 'AC' ? 'AC' : 'NON_AC',
        foodOption: e['foodOption']?.toString() ?? 'WITH_FOOD',
        monthlyRentWithFood: (e['monthlyRentWithFood'] as num?)?.toDouble(),
        monthlyRentWithoutFood: (e['monthlyRentWithoutFood'] as num?)?.toDouble(),
        beds: bedList,
      );
    }).toList();
    parsed.sort((a, b) => naturalCompare(a.number, b.number));
    return parsed;
  }

  List<Tenant> _parseTenantMaps(List<dynamic> tenantsData) {
    return tenantsData.whereType<Map<String, dynamic>>().where((e) => e['status'] != 'MOVED_OUT').map((e) {
      final roomMap = e['room'] as Map<String, dynamic>?;
      final bedMap = e['bed'] as Map<String, dynamic>?;
      final billsList = (e['bills'] as List<dynamic>?) ?? [];
      final monthlyRent = (e['monthlyRent'] as num?)?.toDouble() ?? 0.0;
      final pendingRent = (e['pendingRentAmount'] as num?)?.toDouble() ?? monthlyRent;

      return Tenant(
        id: e['id']?.toString() ?? '',
        name: e['name']?.toString() ?? 'Tenant',
        phone: e['phone']?.toString() ?? '',
        email: e['email']?.toString() ?? '',
        emergencyContact: e['emergencyContact']?.toString(),
        imageUrl: e['imageUrl']?.toString(),
        roomId: roomMap?['id']?.toString() ?? '',
        bedId: bedMap?['id']?.toString() ?? '',
        moveInDate: e['moveInDate'] != null ? DateTime.tryParse(e['moveInDate'].toString()) ?? DateTime.now() : DateTime.now(),
        rentAmount: monthlyRent,
        securityDeposit: (e['securityDeposit'] as num?)?.toDouble() ?? 0.0,
        isPaid: e['paymentStatus'] == 'PAID',
        paymentStatus: (e['hasPendingRequest'] == true || e['paymentStatus'] == 'PENDING') ? 'PENDING' : (e['paymentStatus']?.toString() ?? 'UNPAID'),
        platformFee: (e['platformFee'] as num?)?.toDouble() ?? 9.0,
        propertyId: e['propertyId']?.toString() ?? (roomMap?['propertyId']?.toString() ?? ''),
        rentDueDate: e['rentDueDate'] != null ? DateTime.tryParse(e['rentDueDate'].toString()) ?? DateTime.now() : DateTime.now(),
        pendingRentAmount: pendingRent,
        password: e['tempPassword'] as String? ?? '',
        defaultPaymentMode: e['defaultPaymentMode']?.toString(),
        occupation: e['occupation']?.toString(),
        dateOfBirth: e['dateOfBirth']?.toString(),
        maritalStatus: e['maritalStatus']?.toString(),
        fatherName: e['fatherName']?.toString(),
        permanentAddress: e['permanentAddress']?.toString(),
        villageOrTown: e['villageOrTown']?.toString(),
        houseNo: e['houseNo']?.toString(),
        wardNo: e['wardNo']?.toString(),
        district: e['district']?.toString(),
        state: e['state']?.toString(),
        nationality: e['nationality']?.toString(),
        pinCode: e['pinCode']?.toString(),
        pendingConvenienceFee: (e['pendingConvenienceFee'] as num?)?.toDouble() ?? 0.0,
        foodIncluded: e['foodIncluded'] as bool? ?? true,
        additionalCharges: billsList.whereType<Map<String, dynamic>>().map((b) => AdditionalCharge(
          id: b['id']?.toString() ?? '',
          description: b['description']?.toString() ?? 'Bill',
          amount: (b['amount'] as num?)?.toDouble() ?? 0.0,
          date: b['createdAt'] != null ? DateTime.tryParse(b['createdAt'].toString()) ?? DateTime.now() : DateTime.now(),
          billType: b['type']?.toString() ?? 'OTHER',
          status: b['status']?.toString() ?? 'PENDING',
          billDueDate: b['dueDate'] != null ? DateTime.tryParse(b['dueDate'].toString()) : null,
        )).toList(),
      );
    }).toList();
  }

  void _syncBedOccupancy() {
    for (var room in rooms) {
      for (var bed in room.beds) {
        bed.tenantId = null;
        bed.isAvailable = true;
      }
    }
    for (var tenant in tenants) {
      if (tenant.roomId.isNotEmpty && tenant.bedId.isNotEmpty) {
        final roomIndex = rooms.indexWhere((r) => r.id == tenant.roomId);
        if (roomIndex != -1) {
          final bedIndex = rooms[roomIndex].beds.indexWhere((b) => b.id == tenant.bedId);
          if (bedIndex != -1) {
            rooms[roomIndex].beds[bedIndex].tenantId = tenant.id;
            rooms[roomIndex].beds[bedIndex].isAvailable = false;
          }
        }
      }
    }
  }

  Future<void> refreshTenants() async {
    if (!ApiService.isLoggedIn || ApiService.role != 'ADMIN') return;
    try {
      final tenantsData = await ApiService.fetchTenants(propertyId: effectivePropertyId);
      tenants = _parseTenantMaps(tenantsData);
      _syncBedOccupancy();
      saveToStorage();
      notifyListeners();
    } catch (e) {
      debugPrint('refreshTenants error: $e');
    }
  }

  Future<void> refreshRooms() async {
    if (!ApiService.isLoggedIn || ApiService.role != 'ADMIN') return;
    try {
      final roomsData = await ApiService.fetchRooms(propertyId: effectivePropertyId);
      rooms = _parseRoomMaps(roomsData);
      _syncBedOccupancy();
      saveToStorage();
      notifyListeners();
    } catch (e) {
      debugPrint('refreshRooms error: $e');
    }
  }

  List<Payment> _parsePaymentMaps(List<dynamic> paymentsData) {
    return paymentsData.whereType<Map<String, dynamic>>().map((e) {
      final tId = e['tenantId']?.toString() ?? '';
      Tenant? matchedTenant;
      try {
        matchedTenant = tenants.firstWhere((t) => t.id == tId);
      } catch (_) {}

      String? roomInfo = e['roomNumber']?.toString();
      if (roomInfo == null && matchedTenant != null && matchedTenant.roomId.isNotEmpty) {
        try {
          final r = rooms.firstWhere((room) => room.id == matchedTenant!.roomId);
          String label = formatRoomName(r.number);
          if (matchedTenant.bedId.isNotEmpty) {
            try {
              final b = r.beds.firstWhere((bed) => bed.id == matchedTenant!.bedId);
              label = '${formatRoomName(r.number)} (${formatBedName(b.name)})';
            } catch (_) {}
          }
          roomInfo = label;
        } catch (_) {}
      }

      final explicitPropId = e['propertyId']?.toString();
      final propId = (explicitPropId != null && explicitPropId.isNotEmpty)
          ? explicitPropId
          : (matchedTenant != null && matchedTenant.propertyId.isNotEmpty)
              ? matchedTenant.propertyId
              : (matchedTenant != null && matchedTenant.roomId.isNotEmpty)
                  ? rooms.firstWhere((r) => r.id == matchedTenant!.roomId, orElse: () => Room(id: '', number: '', floor: '', capacity: 0, beds: [])).propertyId
                  : null;

      return Payment(
        id: e['id']?.toString() ?? '',
        tenantId: tId,
        propertyId: propId,
        amount: (e['amount'] as num?)?.toDouble() ?? 0.0,
        method: e['method']?.toString() ?? 'UPI',
        date: e['date'] != null ? DateTime.tryParse(e['date'].toString()) ?? DateTime.now() : DateTime.now(),
        tenantName: e['tenantName']?.toString() ?? matchedTenant?.name ?? 'Tenant',
        roomNumber: roomInfo,
        notes: e['notes']?.toString(),
        billingMonth: e['billingMonth']?.toString(),
        platformFee: (e['platformFee'] as num?)?.toDouble() ?? 0.0,
        rentAmount: (e['rentAmount'] as num?)?.toDouble() ?? 0.0,
        billAmount: (e['billAmount'] as num?)?.toDouble() ?? 0.0,
      );
    }).toList();
  }

  Future<void> loadMorePayments() async {
    if (isLoadingMorePayments || !hasMorePayments || !ApiService.isLoggedIn || ApiService.role != 'ADMIN') {
      return;
    }
    isLoadingMorePayments = true;
    notifyListeners();
    try {
      final pageData = await ApiService.fetchPayments(
        propertyId: effectivePropertyId,
        limit: paymentsPageSize,
        offset: _paymentsOffset,
      );
      final parsed = _parsePaymentMaps(pageData);
      final existingIds = payments.map((p) => p.id).toSet();
      for (final p in parsed) {
        if (!existingIds.contains(p.id)) {
          payments.add(p);
          existingIds.add(p.id);
        }
      }
      _paymentsOffset += pageData.length;
      hasMorePayments = pageData.length >= paymentsPageSize;
    } catch (e) {
      debugPrint('loadMorePayments error: $e');
    } finally {
      isLoadingMorePayments = false;
      notifyListeners();
    }
  }

  /// Ensures all historical payments are loaded in bounded chunks (e.g., before CSV/Excel export).
  Future<void> ensureAllPaymentsLoaded() async {
    if (!hasMorePayments || !ApiService.isLoggedIn || ApiService.role != 'ADMIN') {
      return;
    }
    const int chunkSize = 200;
    final existingIds = payments.map((p) => p.id).toSet();
    while (hasMorePayments) {
      final chunk = await ApiService.fetchPayments(
        propertyId: effectivePropertyId,
        limit: chunkSize,
        offset: _paymentsOffset,
      );
      final parsed = _parsePaymentMaps(chunk);
      for (final p in parsed) {
        if (!existingIds.contains(p.id)) {
          payments.add(p);
          existingIds.add(p.id);
        }
      }
      _paymentsOffset += chunk.length;
      hasMorePayments = chunk.length >= chunkSize;
      if (chunk.isEmpty) break;
    }
    notifyListeners();
  }

  Future<void> refreshPayments() async {
    if (!ApiService.isLoggedIn || ApiService.role != 'ADMIN') return;
    try {
      final paymentsData = await ApiService.fetchPayments(
        propertyId: effectivePropertyId,
        limit: paymentsPageSize,
        offset: 0,
      );
      payments = _parsePaymentMaps(paymentsData);
      _paymentsOffset = paymentsData.length;
      hasMorePayments = paymentsData.length >= paymentsPageSize;
      saveToStorage();
      notifyListeners();
    } catch (e) {
      debugPrint('refreshPayments error: $e');
    }
  }

  Future<void> loadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final roomsRaw = prefs.getString(_roomsKey);
      if (roomsRaw != null) {
        final List<dynamic> decoded = jsonDecode(roomsRaw);
        rooms = decoded.map((e) => Room.fromJson(e as Map<String, dynamic>)).toList();
        rooms.sort((a, b) => naturalCompare(a.number, b.number));
      }

      final tenantsRaw = prefs.getString(_tenantsKey);
      if (tenantsRaw != null) {
        final List<dynamic> decoded = jsonDecode(tenantsRaw);
        tenants = decoded.map((e) => Tenant.fromJson(e as Map<String, dynamic>)).toList();
      }

      final paymentsRaw = prefs.getString(_paymentsKey);
      if (paymentsRaw != null) {
        final List<dynamic> decoded = jsonDecode(paymentsRaw);
        payments = decoded.map((e) => Payment.fromJson(e as Map<String, dynamic>)).toList();
      }

      final storedPgName = prefs.getString(_pgNameKey);
      if (storedPgName != null && storedPgName.isNotEmpty) {
        pgName = storedPgName;
      }
      final storedAdminName = prefs.getString(_adminNameKey);
      if (storedAdminName != null && storedAdminName.isNotEmpty) {
        adminName = storedAdminName;
      }
      final storedPgAddress = prefs.getString(_pgAddressKey);
      if (storedPgAddress != null && storedPgAddress.isNotEmpty) {
        pgAddress = storedPgAddress;
      }

      final propertiesRaw = prefs.getString(_propertiesKey);
      if (propertiesRaw != null) {
        final List<dynamic> decoded = jsonDecode(propertiesRaw);
        properties = decoded.map((e) => PropertyItem.fromJson(e as Map<String, dynamic>)).toList();
      }

      final storedPropId = prefs.getString(_selectedPropertyIdKey);
      if (storedPropId != null && storedPropId.isNotEmpty) {
        selectedPropertyId = storedPropId;
      } else if (properties.isNotEmpty) {
        selectedPropertyId = properties.first.id;
      }

      notifyListeners();
    } catch (e) {
      debugPrint('Error loading from storage: $e');
    }
  }

  Future<void> saveToStorage() async {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_writeToStorageNow());
    });
  }

  Future<void> flushStorage() async {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = null;
    await _writeToStorageNow();
  }

  @override
  void dispose() {
    _saveDebounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _writeToStorageNow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_roomsKey, jsonEncode(rooms.map((r) => r.toJson()).toList()));
      await prefs.setString(_tenantsKey, jsonEncode(tenants.map((t) => t.toJson()).toList()));
      await prefs.setString(_paymentsKey, jsonEncode(payments.map((p) => p.toJson()).toList()));
      if (pgName.isNotEmpty) {
        await prefs.setString(_pgNameKey, pgName);
      }
      if (adminName.isNotEmpty) {
        await prefs.setString(_adminNameKey, adminName);
      }
      if (pgAddress.isNotEmpty) {
        await prefs.setString(_pgAddressKey, pgAddress);
      }
      if (selectedPropertyId != null && selectedPropertyId!.isNotEmpty) {
        await prefs.setString(_selectedPropertyIdKey, selectedPropertyId!);
      }
      if (properties.isNotEmpty) {
        await prefs.setString(_propertiesKey, jsonEncode(properties.map((p) => p.toJson()).toList()));
      }
    } catch (e) {
      debugPrint('Error saving to storage: $e');
    }
  }

  // Filtered rooms and tenants for currently selected PG
  String? get effectivePropertyId =>
      (selectedPropertyId != null && selectedPropertyId != 'ALL')
          ? selectedPropertyId
          : (properties.isNotEmpty ? properties.first.id : null);

  List<Room> get currentRooms {
    final activeId = (selectedPropertyId != null && selectedPropertyId != 'ALL')
        ? selectedPropertyId
        : (properties.isNotEmpty ? properties.first.id : null);
    if (activeId != null) {
      return rooms.where((r) => r.propertyId == activeId).toList();
    }
    return rooms;
  }

  List<Tenant> get currentTenants {
    final activeId = (selectedPropertyId != null && selectedPropertyId != 'ALL')
        ? selectedPropertyId
        : (properties.isNotEmpty ? properties.first.id : null);
    if (activeId != null) {
      final roomIds = currentRooms.map((r) => r.id).toSet();
      return tenants.where((t) {
        if (t.propertyId.isNotEmpty) {
          return t.propertyId == activeId;
        }
        return t.roomId.isNotEmpty && roomIds.contains(t.roomId);
      }).toList();
    }
    return tenants;
  }

  List<Payment> get currentPayments {
    final activeId = (selectedPropertyId != null && selectedPropertyId != 'ALL')
        ? selectedPropertyId
        : (properties.isNotEmpty ? properties.first.id : null);
    if (activeId != null) {
      final currentTenantIds = currentTenants.map((t) => t.id).toSet();
      return payments.where((p) {
        if (p.propertyId != null && p.propertyId!.isNotEmpty) {
          return p.propertyId == activeId;
        }
        return currentTenantIds.contains(p.tenantId);
      }).toList();
    }
    return payments;
  }

  int get totalBeds => currentRooms.fold(0, (sum, room) => sum + room.capacity);
  int get occupiedBeds => totalBeds - availableBeds;
  int get availableBeds => currentRooms.fold(0, (sum, room) => sum + room.availableBeds);
  double get occupancyRate => totalBeds == 0 ? 0 : occupiedBeds / totalBeds;

  // --- Combined Metrics (Rent + Bills) ---
  double get expectedRent => expectedRentOnly + expectedBillsOnly;
  double get collectedRent => collectedRentOnly + collectedBillsOnly;
  double get pendingRent => pendingRentOnly + pendingBillsOnly;

  // --- Rent Only Metrics ---
  double get expectedRentOnly => currentTenants.fold(0.0, (sum, t) => sum + math.max(t.rentAmount, t.pendingRentAmount));
  double get collectedRentOnly => currentTenants.fold(0.0, (sum, t) {
    final bool isPaid = t.isPaid || t.paymentStatus == 'PAID';
    if (isPaid) {
      return sum + math.max(0.0, math.max(t.rentAmount, t.pendingRentAmount) - t.pendingRentAmount);
    }
    if (t.pendingRentAmount > 0 && t.pendingRentAmount < t.rentAmount) {
      return sum + (t.rentAmount - t.pendingRentAmount);
    }
    return sum;
  });
  double get pendingRentOnly => currentTenants.fold(0.0, (sum, t) => sum + t.pendingRentAmount);

  // --- Bills Only Metrics ---
  double get expectedBillsOnly => currentTenants.fold(0.0, (sum, t) => sum + t.totalExpectedBills);
  double get collectedBillsOnly => currentTenants.fold(0.0, (sum, t) => sum + t.totalPaidBills);
  double get pendingBillsOnly => currentTenants.fold(0.0, (sum, t) => sum + t.totalPendingBills);

  bool _isDueDateReached(DateTime? dueDate, {int reminderDaysBeforeDue = 0, bool? isReminderDue}) {
    if (isReminderDue != null) return isReminderDue;
    if (dueDate == null) return true;
    final dueStart = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final reminderStart = dueStart.subtract(Duration(days: reminderDaysBeforeDue));
    final nowStart = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    return !nowStart.isBefore(reminderStart);
  }

  List<Tenant> get newTenantsThisMonth => currentTenants.where((t) => t.moveInDate.month == DateTime.now().month).toList();

  bool _hasRentDueNow(Tenant t) {
    final bool hasPendingRent =
        (t.pendingRentAmount > 0 || (t.rentAmount > 0 && !t.isPaid)) &&
            t.paymentStatus != 'PAID';
    if (!hasPendingRent) return false;
    return _isDueDateReached(
      t.rentDueDate,
      reminderDaysBeforeDue: t.reminderDaysBeforeDue,
      isReminderDue: t.isReminderDue,
    );
  }

  List<Tenant> get unpaidTenants => currentTenants.where((t) {
    return _hasRentDueNow(t) || t.totalPendingBills > 0;
  }).toList();

  List<Tenant> get unpaidRentTenants => currentTenants.where(_hasRentDueNow).toList();

  List<Tenant> get unpaidBillsTenants => currentTenants.where((t) => t.totalPendingBills > 0).toList();

  Future<String?> addTenant(Tenant tenant, {int dueDay = 5}) async {
    tenants.add(tenant);
    // update bed status if assigned
    final roomIdx = rooms.indexWhere((r) => r.id == tenant.roomId);
    if (roomIdx != -1) {
      final bedIdx = rooms[roomIdx].beds.indexWhere((b) => b.id == tenant.bedId);
      if (bedIdx != -1) {
        rooms[roomIdx].beds[bedIdx].isAvailable = false;
        rooms[roomIdx].beds[bedIdx].tenantId = tenant.id;
      }
    }
    notifyListeners();
    
    try {
      final tempPassword = await ApiService.createTenant({
        'name': tenant.name,
        'phone': tenant.phone,
        'email': tenant.email,
        'emergencyContact': tenant.emergencyContact,
        if (tenant.gender != null && tenant.gender!.isNotEmpty) 'gender': tenant.gender,
        'bedId': tenant.bedId.isNotEmpty ? tenant.bedId : null,
        'monthlyRent': tenant.rentAmount,
        'securityDeposit': tenant.securityDeposit,
        'dueDay': dueDay,
        'moveInDate': tenant.moveInDate.toIso8601String(),
        'foodIncluded': tenant.foodIncluded,
      });
      await loadFromAPI();
      return tempPassword;
    } catch (e) {
      debugPrint('Error creating tenant: $e');
      await loadFromAPI();
      rethrow;
    }
  }

  Future<void> recordPayment(String tenantId, double amount, String method, {String paymentType = 'BOTH', DateTime? paymentDate, String? notes}) async {
    final effectiveDate = (paymentDate ?? DateTime.now()).toLocal();
    final payment = Payment(
      id: 'p_${DateTime.now().millisecondsSinceEpoch}',
      tenantId: tenantId,
      amount: amount,
      date: effectiveDate,
      method: method,
      notes: notes,
    );
    payments.add(payment);

    try {
      await ApiService.recordRentPayment({
        'tenantId': tenantId,
        'rentId': 'mock_rent_id',
        'amount': amount,
        'method': method.toUpperCase().replaceAll(' ', '_'),
        'paymentDate': effectiveDate.toUtc().toIso8601String(),
        'paymentType': paymentType,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      });
      // Targeted refresh of only tenants & payments (skipping adminProfile & rooms)
      await Future.wait([refreshTenants(), refreshPayments()]);
    } catch (e) {
      debugPrint('Error recording payment: $e');
      rethrow;
    }

    saveToStorage();
    notifyListeners();
  }

  void markCredentialsSent(String tenantId) {
    final index = tenants.indexWhere((t) => t.id == tenantId);
    if (index != -1) {
      tenants[index].credentialsSent = true;
      saveToStorage();
      notifyListeners();
    }
  }

  void markCredentialsSentByPhone(String phone) {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    final index = tenants.indexWhere((t) {
      final tPhone = t.phone.replaceAll(RegExp(r'\D'), '');
      return tPhone.isNotEmpty && cleanPhone.isNotEmpty && (tPhone.endsWith(cleanPhone) || cleanPhone.endsWith(tPhone));
    });
    if (index != -1) {
      tenants[index].credentialsSent = true;
      saveToStorage();
      notifyListeners();
    }
  }

  Future<void> addRoom(Room room, {List<String>? bedLabels}) async {
    try {
      final targetPropertyId = room.propertyId.isNotEmpty
          ? room.propertyId
          : (selectedPropertyId != null && selectedPropertyId != 'ALL' ? selectedPropertyId : null);

      await ApiService.createRoom({
        'roomNumber': room.number,
        'floorNumber': room.floor,
        'capacity': room.capacity,
        'roomType': room.roomType,
        'foodOption': room.foodOption,
        if (room.monthlyRentWithFood != null) 'monthlyRentWithFood': room.monthlyRentWithFood,
        if (room.monthlyRentWithoutFood != null) 'monthlyRentWithoutFood': room.monthlyRentWithoutFood,
        if (targetPropertyId != null) 'propertyId': targetPropertyId,
        if (bedLabels != null && bedLabels.isNotEmpty) 'bedLabels': bedLabels,
      });
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error creating room: $e');
      await loadFromAPI();
      rethrow;
    }
  }

  Future<void> updateRoom(
    String roomId, {
    String? roomNumber,
    String? floorNumber,
    int? capacity,
    String? roomType,
    String? foodOption,
    double? monthlyRentWithFood,
    double? monthlyRentWithoutFood,
  }) async {
    try {
      final index = rooms.indexWhere((r) => r.id == roomId);
      if (index != -1) {
        final current = rooms[index];
        if (roomNumber != null) current.number = roomNumber;
        if (floorNumber != null) current.floor = floorNumber;
        if (capacity != null) current.capacity = capacity;
        if (roomType != null) current.roomType = roomType.toUpperCase() == 'AC' ? 'AC' : 'NON_AC';
        if (foodOption != null) current.foodOption = foodOption;
        if (monthlyRentWithFood != null) current.monthlyRentWithFood = monthlyRentWithFood;
        if (monthlyRentWithoutFood != null) current.monthlyRentWithoutFood = monthlyRentWithoutFood;
        notifyListeners();
      }

      await ApiService.updateRoom(roomId, {
        if (roomNumber != null) 'roomNumber': roomNumber,
        if (floorNumber != null) 'floorNumber': floorNumber,
        if (capacity != null) 'capacity': capacity,
        if (roomType != null) 'roomType': roomType,
        if (foodOption != null) 'foodOption': foodOption,
        if (monthlyRentWithFood != null) 'monthlyRentWithFood': monthlyRentWithFood,
        if (monthlyRentWithoutFood != null) 'monthlyRentWithoutFood': monthlyRentWithoutFood,
      });
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error updating room: $e');
      rethrow;
    }
  }

  Future<void> deleteRoom(String roomId) async {
    try {
      await ApiService.deleteRoom(roomId);
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error deleting room: $e');
      rethrow;
    }
  }

  Future<void> addBed(String roomId, String bedName) async {
    try {
      await ApiService.addBed(roomId, bedName);
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error adding bed: $e');
      rethrow;
    }
  }

  Future<void> updateBed(String bedId, String newLabel) async {
    try {
      await ApiService.updateBed(bedId, {'label': newLabel});
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error updating bed: $e');
      rethrow;
    }
  }

  Future<void> removeBed(String roomId, String bedId) async {
    try {
      await ApiService.deleteBed(bedId);
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error removing bed: $e');
      rethrow;
    }
  }

  Future<void> editTenantFinancials(
    String tenantId,
    double? rentAmount,
    double? securityDeposit,
    int? rentDueDay,
    String? paymentMode, {
    bool? foodIncluded,
    String? moveInDate,
  }) async {
    try {
      await ApiService.updateTenantFinancials(
        tenantId: tenantId,
        rentAmount: rentAmount,
        securityDeposit: securityDeposit,
        rentDueDay: rentDueDay,
        paymentMode: paymentMode,
        foodIncluded: foodIncluded,
        moveInDate: moveInDate,
      );
      await loadFromAPI();
    } catch (e) {
      debugPrint('Error updating tenant financials: $e');
      rethrow;
    }
  }

  Future<void> editBillAmount(String billId, double newAmount) async {
    try {
      await ApiService.updateBill(billId, newAmount);
      await loadFromAPI();
    } catch (e) {
      debugPrint('Error updating bill: $e');
      rethrow;
    }
  }

  Future<void> addBillToTenants(List<String> tenantIds, double splitAmount, String description) async {
    if (tenantIds.isEmpty) return;

    final tenant = tenants.where((t) => t.id == tenantIds.first).firstOrNull;
    if (tenant != null && tenant.roomId.isNotEmpty) {
      try {
        await ApiService.generateRoomCurrentBill({
          'roomId': tenant.roomId,
          'totalAmount': splitAmount * tenantIds.length,
          'splitType': 'CUSTOM',
          'customSplits': tenantIds.map((id) => {
            'tenantProfileId': id,
            'value': splitAmount
          }).toList(),
          'description': description,
        });
        await loadFromAPI();
        await saveToStorage();
      } catch (e) {
        debugPrint('Error generating bill: $e');
        rethrow;
      }
    }
  }

  Future<void> addBillWithCustomSplits({
    required String roomId,
    required double totalAmount,
    required Map<String, double> splitsByTenantId,
    required String description,
  }) async {
    final nonZeroSplits = splitsByTenantId.entries.where((e) => e.value > 0).toList();
    if (nonZeroSplits.isEmpty) return;

    try {
      await ApiService.generateRoomCurrentBill({
        'roomId': roomId,
        'totalAmount': totalAmount,
        'splitType': 'CUSTOM',
        'customSplits': nonZeroSplits.map((e) => {
          'tenantProfileId': e.key,
          'value': e.value,
        }).toList(),
        'description': description,
      });
      await loadFromAPI();
      await saveToStorage();
    } catch (e) {
      debugPrint('Error generating custom split bill: $e');
      rethrow;
    }
  }

  Future<void> addBillToPgTenants({
    String? propertyId,
    required double totalAmount,
    required String splitType,
    List<String>? tenantIds,
    Map<String, double>? splitsByTenantId,
    required String description,
  }) async {
    final targetPropertyId = propertyId ?? effectivePropertyId;
    final payload = <String, dynamic>{
      if (targetPropertyId != null && targetPropertyId.isNotEmpty)
        'propertyId': targetPropertyId,
      'totalAmount': totalAmount,
      'splitType': splitType,
      'description': description,
    };

    if (splitType == 'EQUAL') {
      final ids = (tenantIds ?? []).toSet().toList();
      if (ids.isEmpty) return;
      payload['tenantProfileIds'] = ids;
    } else {
      final nonZeroSplits = (splitsByTenantId ?? {}).entries.where((e) => e.value > 0).toList();
      if (nonZeroSplits.isEmpty) return;
      payload['customSplits'] = nonZeroSplits
          .map((e) => {
                'tenantProfileId': e.key,
                'value': e.value,
              })
          .toList();
    }

    try {
      await ApiService.generateTenantsCurrentBill(payload);
      await loadFromAPI(showLoading: false);
      await saveToStorage();
    } catch (e) {
      debugPrint('Error generating PG tenant split bill: $e');
      rethrow;
    }
  }

  Future<void> allocateTenant(String tenantId, String roomId, String bedId, {
    double rentAmount = 0.0,
    double securityDeposit = 0.0,
    DateTime? moveInDate,
  }) async {
    final tenantIdx = tenants.indexWhere((t) => t.id == tenantId);
    if (tenantIdx != -1) {
      final t = tenants[tenantIdx];
      t.roomId = roomId;
      t.bedId = bedId;
      t.rentAmount = rentAmount;
      t.securityDeposit = securityDeposit;
      if (moveInDate != null) t.moveInDate = moveInDate;
    }

    final roomIdx = rooms.indexWhere((r) => r.id == roomId);
    if (roomIdx != -1) {
      final bedIdx = rooms[roomIdx].beds.indexWhere((b) => b.id == bedId);
      if (bedIdx != -1) {
        rooms[roomIdx].beds[bedIdx].isAvailable = false;
        rooms[roomIdx].beds[bedIdx].tenantId = tenantId;
      }
    }
    notifyListeners();

    try {
      await ApiService.allocateTenantToBed(
        tenantId, 
        bedId,
        rentAmount: rentAmount,
        securityDeposit: securityDeposit,
        moveInDate: moveInDate?.toIso8601String(),
      );
      await Future.wait([refreshTenants(), refreshRooms()]);
    } catch (e) {
      debugPrint('Error allocating tenant: $e');
      await Future.wait([refreshTenants(), refreshRooms()]);
      rethrow;
    }

    saveToStorage();
    notifyListeners();
  }

  Future<void> vacateTenant(String tenantId) async {
    try {
      await ApiService.vacateTenant(tenantId);
    } catch (e) {
      debugPrint('Error vacating tenant: $e');
      rethrow;
    }

    var tenantIndex = tenants.indexWhere((t) => t.id == tenantId);
    if (tenantIndex != -1) {
      var tenant = tenants[tenantIndex];
      for (var room in rooms) {
        if (room.id == tenant.roomId) {
          for (var bed in room.beds) {
            if (bed.id == tenant.bedId || bed.tenantId == tenantId) {
              bed.isAvailable = true;
              bed.tenantId = null;
            }
          }
        }
      }
      tenants.removeAt(tenantIndex);
      await saveToStorage();
      notifyListeners();
    }
  }

  void reset() {
    rooms = [];
    tenants = [];
    payments = [];
    properties = [];
    selectedPropertyId = null;
    pgName = '';
    adminName = '';
    pgAddress = '';
    isLoading = false;
    lastSyncError = null;
    isNavBarHidden = false;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove(_roomsKey);
      prefs.remove(_tenantsKey);
      prefs.remove(_paymentsKey);
      prefs.remove(_pgNameKey);
      prefs.remove(_adminNameKey);
      prefs.remove(_pgAddressKey);
      prefs.remove(_propertiesKey);
      prefs.remove(_selectedPropertyIdKey);
    }).catchError((_) {});
  }
}

