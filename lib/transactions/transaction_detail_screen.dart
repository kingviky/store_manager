import 'package:flutter/material.dart';
import 'package:store_manager/models/transaction.dart';
import 'package:store_manager/servises/pdf_invoice_service.dart';
import 'package:printing/printing.dart';

class TransactionDetailScreen extends StatelessWidget {
  final Transaction transaction;
  final PdfInvoiceService pdfInvoiceService = PdfInvoiceService();

  TransactionDetailScreen({super.key, required this.transaction});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: () async {
              final pdfBytes = await pdfInvoiceService.generateInvoice(transaction);
              await Printing.layoutPdf(onLayout: (format) => pdfBytes);
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Customer: ${transaction.customerName}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Date: ${transaction.date}', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 16),
            const Text('Items:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Expanded(
              child: ListView.builder(
                itemCount: transaction.items.length,
                itemBuilder: (context, index) {
                  final item = transaction.items[index];
                  return ListTile(
                    title: Text(item.productName),
                    subtitle: Text('Quantity: ${item.quantity}'),
                    trailing: Text('\$${(item.price * item.quantity).toStringAsFixed(2)}'),
                  );
                },
              ),
            ),
            const Divider(),
            ListTile(
              title: const Text('Subtotal', style: TextStyle(fontWeight: FontWeight.bold)),
              trailing: Text('\$${transaction.items.fold(0.0, (sum, item) => sum + (item.quantity * item.price)).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              title: const Text('Discount'),
              trailing: Text('-\$${transaction.discount.toStringAsFixed(2)}'),
            ),
            ListTile(
              title: const Text('Total', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              trailing: Text('\$${transaction.totalAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
