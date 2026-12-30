/// Modelos de proveedores (`/api/v1/suppliers`). Dart puro.
library;

import 'package:cobros_front/features/inventory/domain/inventory_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';

String? _trimToNull(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// Contacto de un proveedor, en el orden de captura (`position`).
class SupplierContact {
  const SupplierContact({
    required this.id,
    required this.name,
    this.jobTitle,
    this.phone,
    this.email,
  });

  factory SupplierContact.fromJson(Map<String, dynamic> json) =>
      SupplierContact(
        id: json['id'] as String,
        name: json['name'] as String,
        jobTitle: json['jobTitle'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
      );

  final String id;
  final String name;
  final String? jobTitle;
  final String? phone;
  final String? email;

  SupplierContactDraft toDraft() => SupplierContactDraft(
    name: name,
    jobTitle: jobTitle,
    phone: phone,
    email: email,
  );
}

/// Contacto que se envía al guardar (sin `id`: `PUT` reemplaza la lista).
class SupplierContactDraft {
  const SupplierContactDraft({
    required this.name,
    this.jobTitle,
    this.phone,
    this.email,
  });

  final String name;
  final String? jobTitle;
  final String? phone;
  final String? email;

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'jobTitle': _trimToNull(jobTitle),
    'phone': _trimToNull(phone),
    'email': _trimToNull(email),
  };
}

/// Renglón de `GET /suppliers`.
class SupplierSummary {
  const SupplierSummary({
    required this.id,
    required this.legalName,
    this.tradeName,
    this.rfc,
    this.phone,
    this.email,
    required this.creditDays,
    required this.isActive,
    required this.contactCount,
    required this.updatedAt,
  });

  factory SupplierSummary.fromJson(Map<String, dynamic> json) =>
      SupplierSummary(
        id: json['id'] as String,
        legalName: json['legalName'] as String,
        tradeName: json['tradeName'] as String?,
        rfc: json['rfc'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        creditDays: json['creditDays'] as int,
        isActive: json['isActive'] as bool,
        contactCount: json['contactCount'] as int,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  final String id;
  final String legalName;
  final String? tradeName;
  final String? rfc;
  final String? phone;
  final String? email;
  final int creditDays;
  final bool isActive;
  final int contactCount;
  final DateTime updatedAt;

  /// Nombre comercial si hay; si no, la razón social.
  String get displayName => tradeName ?? legalName;
}

/// `GET /suppliers/:id` y la respuesta de alta, edición, desactivar y
/// reactivar.
class SupplierDetail extends SupplierSummary {
  const SupplierDetail({
    required super.id,
    required super.legalName,
    super.tradeName,
    super.rfc,
    super.phone,
    super.email,
    required super.creditDays,
    required super.isActive,
    required super.contactCount,
    required super.updatedAt,
    this.address,
    this.notes,
    required this.contacts,
    required this.createdAt,
    this.deactivatedAt,
  });

  factory SupplierDetail.fromJson(Map<String, dynamic> json) {
    final s = SupplierSummary.fromJson(json);
    final deactivatedAt = json['deactivatedAt'] as String?;
    return SupplierDetail(
      id: s.id,
      legalName: s.legalName,
      tradeName: s.tradeName,
      rfc: s.rfc,
      phone: s.phone,
      email: s.email,
      creditDays: s.creditDays,
      isActive: s.isActive,
      contactCount: s.contactCount,
      updatedAt: s.updatedAt,
      address: json['address'] as String?,
      notes: json['notes'] as String?,
      contacts: [
        for (final c in json['contacts'] as List<dynamic>)
          SupplierContact.fromJson(c as Map<String, dynamic>),
      ],
      createdAt: DateTime.parse(json['createdAt'] as String),
      deactivatedAt: deactivatedAt == null
          ? null
          : DateTime.parse(deactivatedAt),
    );
  }

  final String? address;
  final String? notes;

  /// En el orden de captura (`position`).
  final List<SupplierContact> contacts;
  final DateTime createdAt;
  final DateTime? deactivatedAt;

  SupplierDraft toDraft() => SupplierDraft(
    legalName: legalName,
    tradeName: tradeName,
    rfc: rfc,
    phone: phone,
    email: email,
    address: address,
    creditDays: creditDays,
    notes: notes,
    contacts: [for (final c in contacts) c.toDraft()],
  );
}

typedef SupplierPage = InventoryPage<SupplierSummary>;

/// Alta y edición completa (`POST` y `PUT /suppliers`): `PUT` reemplaza
/// todo, así que [toJson] manda todas las claves (vacío → `null`).
class SupplierDraft {
  const SupplierDraft({
    required this.legalName,
    this.tradeName,
    this.rfc,
    this.phone,
    this.email,
    this.address,
    this.creditDays = 0,
    this.notes,
    this.contacts = const [],
  });

  final String legalName;
  final String? tradeName;
  final String? rfc;
  final String? phone;
  final String? email;
  final String? address;
  final int creditDays;
  final String? notes;
  final List<SupplierContactDraft> contacts;

  Map<String, dynamic> toJson() {
    final rfc = this.rfc == null ? null : normalizeRfc(this.rfc!);
    return {
      'legalName': legalName.trim(),
      'tradeName': _trimToNull(tradeName),
      'rfc': rfc == null || rfc.isEmpty ? null : rfc,
      'phone': _trimToNull(phone),
      'email': _trimToNull(email),
      'address': _trimToNull(address),
      'creditDays': creditDays,
      'notes': _trimToNull(notes),
      'contacts': [for (final c in contacts) c.toJson()],
    };
  }
}
