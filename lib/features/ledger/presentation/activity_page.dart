import 'package:flutter/material.dart';

import '../../../core/app_scope.dart';
import '../../../core/harare_time.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/ledger_entry.dart';
import 'entry_widgets.dart';
import 'import_page.dart';
import 'transaction_page.dart';

enum ActivityFilter {
  all('All'),
  cashIn('Cash In'),
  cashOut('Cash Out'),
  movements('Movements'),
  review('Needs review');

  const ActivityFilter(this.label);

  final String label;

  bool accepts(LedgerEntry e) => switch (this) {
    all => true,
    cashIn => e.kind == EntryKind.cashIn,
    cashOut => e.kind == EntryKind.cashOut,
    movements => e.kind != EntryKind.cashIn && e.kind != EntryKind.cashOut,
    review => e.status.isUnresolved,
  };
}

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});

  @override
  State<ActivityPage> createState() => ActivityPageState();
}

class ActivityPageState extends State<ActivityPage> {
  final _search = TextEditingController();
  ActivityFilter _filter = ActivityFilter.all;
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void showReview() => setState(() {
    _search.clear();
    _filter = ActivityFilter.review;
  });

  bool _matches(LedgerEntry e) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    final digits = query.replaceAll(RegExp(r'[\s\-+]'), '');
    return (e.name?.toLowerCase().contains(query) ?? false) ||
        (e.reference?.toLowerCase().contains(query) ?? false) ||
        (RegExp(r'^\d+$').hasMatch(digits) &&
            ((e.number?.contains(digits) ?? false) ||
                (e.sender?.contains(digits) ?? false)));
  }

  @override
  Widget build(BuildContext context) {
    final ledger = AppScope.of(context).ledger;
    final shown = [
      for (final e in ledger.entries)
        if (_filter.accepts(e) && _matches(e)) e,
    ];
    final toReview = ledger.entries.where((e) => e.status.isUnresolved).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppLayout.twoPaneWidth;
        final selected = isWide
            ? shown.where((e) => e.id == _selectedId).firstOrNull ??
                  shown.firstOrNull
            : null;
        void open(LedgerEntry e) => isWide
            ? setState(() => _selectedId = e.id)
            : openTransaction(context, e.id);

        return SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isWide
                    ? AppLayout.maxWideWidth
                    : AppLayout.maxContentWidth + 32,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 9,
                    child: CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          sliver: SliverToBoxAdapter(
                            child: _header(ledger.entries.isEmpty, toReview),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: _list(
                            shown,
                            ledger.entries.isEmpty,
                            ledger.now(),
                            isWide,
                            selected,
                            open,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected != null)
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(4, 12, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SectionTitle(
                              selected.kind.label,
                              trailing: TransactionMenu(entry: selected),
                            ),
                            const SizedBox(height: 6),
                            TransactionDetails(
                              key: ValueKey(selected.id),
                              entry: selected,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(bool isEmpty, int toReview) {
    final ledger = AppScope.read(context).ledger;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        ScreenTitle(
          'Activity',
          trailing: isEmpty
              ? null
              : TextButton.icon(
                  onPressed: () => openImport(context),
                  icon: const Icon(Icons.move_to_inbox_rounded, size: 19),
                  label: const Text('Import SMS'),
                ),
        ),
        if (ledger.loadFailed || ledger.saveFailed)
          StorageNotice(
            loadFailed: ledger.loadFailed,
            saveFailed: ledger.saveFailed,
          ),
        if (!isEmpty) ...[
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Name, number or reference',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final filter in ActivityFilter.values)
                ChoicePill(
                  label: filter == ActivityFilter.review && toReview > 0
                      ? '${filter.label} · $toReview'
                      : filter.label,
                  isSelected: filter == _filter,
                  onTap: () => setState(() => _filter = filter),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _list(
    List<LedgerEntry> shown,
    bool isEmpty,
    DateTime now,
    bool isWide,
    LedgerEntry? selected,
    ValueChanged<LedgerEntry> open,
  ) {
    if (isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
          child: EmptyState(
            icon: Icons.receipt_long_rounded,
            title: 'No activity yet',
            action: 'Import SMS',
            onAction: () => openImport(context),
          ),
        ),
      );
    }
    if (shown.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(
            'Nothing found.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.palette.muted, fontSize: 15),
          ),
        ),
      );
    }
    final days = <DateTime, List<LedgerEntry>>{};
    for (final e in shown) {
      days.putIfAbsent(startOfHarareDay(e.occurredAt), () => []).add(e);
    }
    final groups = days.entries.toList();
    return SliverList.builder(
      itemCount: groups.length + 1,
      itemBuilder: (context, index) {
        if (index == groups.length) {
          return const Padding(
            padding: EdgeInsets.only(top: 14),
            child: FinePrint(
              'Only confirmed and recorded items count in totals.',
            ),
          );
        }
        final MapEntry(key: day, value: entries) = groups[index];
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                isSameHarareDay(day, now)
                    ? 'Today, ${formatDay(day)}'
                    : formatDay(day),
              ),
              Panel(
                padding: isWide
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  children: [
                    for (final (i, e) in entries.indexed)
                      if (isWide)
                        _TableRow(
                          entry: e,
                          isSelected: e.id == selected?.id,
                          isLast: i == entries.length - 1,
                          onTap: () => open(e),
                        )
                      else
                        EntryRow(
                          entry: e,
                          isLast: i == entries.length - 1,
                          onTap: () => open(e),
                        ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One line per record, for tablets.
class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.entry,
    required this.isSelected,
    required this.isLast,
    required this.onTap,
  });

  final LedgerEntry entry;
  final bool isSelected;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget cell(
      int flex,
      String text, {
      bool strong = false,
      bool end = false,
    }) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Text(
          text,
          textAlign: end ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            color: p.ink,
            fontSize: 14,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
    );
    return Semantics(
      selected: isSelected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: BoxDecoration(
            color: isSelected ? p.accentSoft : null,
            border: isLast ? null : Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              cell(5, formatClock(entry.occurredAt)),
              cell(9, entry.kind.label),
              cell(
                12,
                entry.status == EntryStatus.unmatched &&
                        entry.kind != EntryKind.cashOut
                    ? 'No dial found'
                    : entry.who ?? '—',
                strong: true,
              ),
              cell(9, entry.signedAmount, strong: true, end: true),
              Expanded(flex: 11, child: StatusText(entry.status)),
            ],
          ),
        ),
      ),
    );
  }
}
