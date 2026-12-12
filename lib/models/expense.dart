// Could: one expense for the Money screen (table `expenses`, SPEC §6.4).

class Expense {
  final int? id;
  final int amount; // rupees, > 0
  final String category;
  final String? note;
  final String date; // YYYY-MM-DD

  const Expense({
    this.id,
    required this.amount,
    required this.category,
    this.note,
    required this.date,
  });

  factory Expense.fromMap(Map<String, Object?> map) {
    return Expense(
      id: map['id'] as int?,
      amount: map['amount'] as int,
      category: map['category'] as String,
      note: map['note'] as String?,
      date: map['date'] as String,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'amount': amount,
      'category': category,
      'note': note,
      'date': date,
    };
  }
}
