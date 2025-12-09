import 'dart:convert';

class Transaction {
  final String id;
  final DateTime date;
  final String customerName;
  final List<TransactionItem> items;
  final double totalAmount;
  final double discount;

  Transaction({
    required this.id,
    required this.date,
    required this.customerName,
    required this.items,
    required this.totalAmount,
    required this.discount,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: json['_id'],
      date: DateTime.parse(json['date']),
      customerName: json['customer_name'],
      items: (json['items'] as List)
          .map((item) => TransactionItem.fromJson(item))
          .toList(),
      totalAmount: json['total_amount'].toDouble(),
      discount: json['discount'].toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'date': date.toIso8601String(),
      'customer_name': customerName,
      'items': items.map((item) => item.toJson()).toList(),
      'total_amount': totalAmount,
      'discount': discount,
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'],
      date: DateTime.parse(map['date']),
      customerName: map['customerName'],
      items: (jsonDecode(map['items']) as List)
          .map((item) => TransactionItem.fromJson(item))
          .toList(),
      totalAmount: map['totalAmount'],
      discount: map['discount'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date.toIso8601String(),
      'customerName': customerName,
      'items': jsonEncode(items.map((item) => item.toJson()).toList()),
      'totalAmount': totalAmount,
      'discount': discount,
    };
  }
}

class TransactionItem {
  final String productId;
  final String productName;
  final int quantity;
  final double price;

  TransactionItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.price,
  });

  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    return TransactionItem(
      productId: json['product_id'],
      productName: json['product_name'],
      quantity: json['quantity'],
      price: json['price'].toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'product_id': productId,
      'product_name': productName,
      'quantity': quantity,
      'price': price,
    };
  }
}
