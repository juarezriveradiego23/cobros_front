import 'package:material_ui/material_ui.dart';

import 'package:cobros_front/features/suppliers/domain/supplier_models.dart';
import 'package:cobros_front/features/suppliers/domain/supplier_rules.dart';

/// Campos de un contacto en captura. Quien crea la lista la libera con
/// [dispose].
class ContactEntry {
  ContactEntry([SupplierContactDraft? draft])
    : name = TextEditingController(text: draft?.name ?? ''),
      jobTitle = TextEditingController(text: draft?.jobTitle ?? ''),
      phone = TextEditingController(text: draft?.phone ?? ''),
      email = TextEditingController(text: draft?.email ?? '');

  final TextEditingController name;
  final TextEditingController jobTitle;
  final TextEditingController phone;
  final TextEditingController email;

  SupplierContactDraft toDraft() => SupplierContactDraft(
    name: name.text,
    jobTitle: jobTitle.text,
    phone: phone.text,
    email: email.text,
  );

  void dispose() {
    name.dispose();
    jobTitle.dispose();
    phone.dispose();
    email.dispose();
  }
}

/// Contactos del proveedor dentro del `Form` del formulario: agregar, editar
/// y quitar, hasta [maxSupplierContacts]. Cambia [contacts] en su lugar y
/// avisa con [onChanged]. Con [enabled] `false` es de solo lectura.
class ContactsEditor extends StatelessWidget {
  const ContactsEditor({
    super.key,
    required this.contacts,
    required this.onChanged,
    this.enabled = true,
  });

  final List<ContactEntry> contacts;
  final VoidCallback onChanged;
  final bool enabled;

  void _add() {
    contacts.add(ContactEntry());
    onChanged();
  }

  void _remove(int index) {
    final entry = contacts.removeAt(index);
    onChanged();
    WidgetsBinding.instance.addPostFrameCallback((_) => entry.dispose());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Contactos',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (enabled)
              TextButton.icon(
                key: const Key('contacts-add'),
                onPressed: contacts.length >= maxSupplierContacts ? null : _add,
                icon: const Icon(Icons.person_add_alt_outlined),
                label: const Text('Agregar contacto'),
              ),
          ],
        ),
        if (contacts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sin contactos'),
          ),
        if (enabled && contacts.length >= maxSupplierContacts)
          const Text('Máximo $maxSupplierContacts contactos'),
        for (final (index, contact) in contacts.indexed)
          Card(
            key: ObjectKey(contact),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: Key('contact-$index-name'),
                          controller: contact.name,
                          enabled: enabled,
                          maxLength: contactNameMax,
                          decoration: const InputDecoration(
                            labelText: 'Nombre',
                          ),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? 'Escribe el nombre del contacto'
                              : null,
                        ),
                      ),
                      if (enabled)
                        IconButton(
                          key: Key('contact-$index-remove'),
                          tooltip: 'Quitar contacto',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(index),
                        ),
                    ],
                  ),
                  TextFormField(
                    key: Key('contact-$index-job-title'),
                    controller: contact.jobTitle,
                    enabled: enabled,
                    maxLength: contactJobTitleMax,
                    decoration: const InputDecoration(
                      labelText: 'Puesto (opcional)',
                    ),
                  ),
                  TextFormField(
                    key: Key('contact-$index-phone'),
                    controller: contact.phone,
                    enabled: enabled,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Teléfono (opcional)',
                    ),
                    validator: (v) => phoneProblem(v ?? ''),
                  ),
                  TextFormField(
                    key: Key('contact-$index-email'),
                    controller: contact.email,
                    enabled: enabled,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Correo (opcional)',
                    ),
                    validator: (v) => emailProblem(v ?? ''),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
