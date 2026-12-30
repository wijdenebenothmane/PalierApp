import 'package:flutter/widgets.dart';

enum LinkStatus { linked, sent, received }

/// Another account: linked, asked by us and not answered yet, or asking us.
class Link {
  const Link({required this.id, required this.userId, required this.name, required this.email, required this.status});

  factory Link.fromJson(dynamic j) => Link(id: j['id'], userId: j['userId'], name: j['name'], email: j['email'], status: LinkStatus.values.byName(j['status']));

  final String id, userId, name, email;
  final LinkStatus status;

  Map<String, dynamic> toJson() => {'id': id, 'userId': userId, 'name': name, 'email': email, 'status': status.name};
}

String initialOf(String? name) => name == null || name.isEmpty ? '?' : name.characters.first.toUpperCase();
String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;
