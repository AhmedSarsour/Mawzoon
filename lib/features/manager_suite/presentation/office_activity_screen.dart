import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/office.dart';
import '../domain/office_copy.dart';
import 'office_widgets.dart';

/// Who changed what: stock counts, prices, offers, cancellations. Written by
/// the database itself, so no screen can forget to log. Read-only.
class OfficeActivityScreen extends StatefulWidget {
  /// Creates the screen.
  const OfficeActivityScreen({required this.office, super.key});

  /// Where the log comes from.
  final OfficeGateway office;

  @override
  State<OfficeActivityScreen> createState() => _OfficeActivityScreenState();
}

class _OfficeActivityScreenState extends State<OfficeActivityScreen> {
  String? _area;
  List<ActivityRow> _rows = <ActivityRow>[];
  int? _next;
  bool _loading = true;
  bool _failed = false;
  bool _more = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final int gen = ++_gen;
    setState(() {
      if (more) {
        _more = true;
      } else {
        _loading = true;
      }
    });
    final ActivityPage? page = await widget.office.activity(
      area: _area,
      before: more ? _next : null,
    );
    if (!mounted || gen != _gen) return;
    setState(() {
      _loading = false;
      _more = false;
      _failed = page == null;
      if (page != null) {
        _rows = more ? <ActivityRow>[..._rows, ...page.rows] : page.rows;
        _next = page.nextBefore;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    return Column(
      children: <Widget>[
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            context.space.comfortable,
            0,
            context.space.comfortable,
            context.space.snug,
          ),
          child: OfficeChips(
            chips: <OfficeChip>[
              OfficeChip(
                label: t('الكل', 'All'),
                active: _area == null,
                onTap: () {
                  _area = null;
                  _load();
                },
              ),
              for (final String a in activityAreas)
                OfficeChip(
                  label: areaName(a, language),
                  active: _area == a,
                  onTap: () {
                    _area = a;
                    _load();
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: _rows.isEmpty
              ? OfficeStatus(
                  loading: _loading,
                  failed: _failed,
                  emptyText: t('لا سجلّ بعد', 'Nothing logged yet'),
                  onRetry: _load,
                )
              : ListView(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.space.comfortable,
                    0,
                    context.space.comfortable,
                    context.space.section,
                  ),
                  children: <Widget>[
                    for (final ActivityRow r in _rows)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          bottom: context.space.snug,
                        ),
                        child: _ActivityTile(row: r),
                      ),
                    if (_next != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OfficeChip(
                          label: _more
                              ? t('جارٍ التحميل…', 'Loading…')
                              : t('عرض المزيد', 'Load more'),
                          active: false,
                          onTap: () {
                            if (!_more) _load(more: true);
                          },
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.row});

  final ActivityRow row;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final ActivityText text = describeActivity(row, language);
    final DateTime at = row.at.toLocal();
    final String when = '${at.day}/${at.month} '
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return OfficeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: MawzoonText(text.headline, style: context.type.body),
              ),
              ltrText(
                context,
                when,
                context.type.caption,
                color: context.colors.inkSoft,
              ),
            ],
          ),
          for (final String line in text.details)
            MawzoonText(
              line,
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
        ],
      ),
    );
  }
}
