import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/share_document.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/lock_gate.dart';
import '../domain/payment_proof.dart';

Future<void> openReceipt(BuildContext context, String id) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => ReceiptPage(id: id)));

class ReceiptPage extends StatefulWidget {
  const ReceiptPage({required this.id, super.key});

  final String id;

  @override
  State<ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends State<ReceiptPage> {
  bool _showFullName = false;

  @override
  Widget build(BuildContext context) {
    final entry = AppScope.of(context).ledger.entry(widget.id);
    final proof = entry == null
        ? null
        : PaymentProof.of(entry, showFullName: _showFullName);
    final document = proof?.toDocument();
    return LockGate(
      child: PageScaffold(
        title: 'Proof of payment',
        children: document == null
            ? const [
                Notice(
                  'Only confirmed payments have proof.',
                  tone: Tone.danger,
                ),
              ]
            : [
                ShareDocumentPreview(document),
                if (proof!.name != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Show full name',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: _showFullName,
                    onChanged: (on) => setState(() => _showFullName = on),
                  ),
                ShareDocumentButtons(
                  document: document,
                  name: 'payment-record.png',
                  title: 'Proof of payment',
                  shareLabel: 'Share image',
                ),
                const FinePrint(
                  'Your balance, commission and numbers are left out.',
                  icon: Icons.lock_outline_rounded,
                ),
              ],
      ),
    );
  }
}
