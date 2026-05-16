import 'dart:convert';

class BVR {
  final String id;
  final String content; // file path
  final DateTime date;
  final int color;
  final String? location; // lat,lng or address

  BVR({
    required this.id,
    required this.content,
    required this.date,
    required this.color,
    this.location,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'content': content,
      'date': date.toIso8601String(),
      'color': color,
      'location': location,
    };
  }

  factory BVR.fromMap(Map<String, dynamic> map) {
    return BVR(
      id: map['id'],
      content: map['content'],
      date: DateTime.parse(map['date']),
      color: map['color'],
      location: map['location'],
    );
  }

  String toJson() => json.encode(toMap());

  factory BVR.fromJson(String source) => BVR.fromMap(json.decode(source));
}
