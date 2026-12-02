import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/office.dart';
import '../domain/office_copy.dart';
import '../domain/office_help.dart';
import 'manager_layout.dart';
import 'office_page_header.dart';
import 'office_segmented.dart';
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OfficePageHeader(
          title: t('السجل', 'Activity'),
          help: OfficeHelpPage.activity,
          trailing: <Widget>[
            OfficeSegmented<String?>(
              values: const <String?>[null, ...activityAreas],
              selected: _area,
              label: (String? a) =>
                  a == null ? t('الكل', 'All') : areaName(a, language),
              onSelected: (String? a) {
                _area = a;
                _load();
              },
            ),
          ],
        ),
        Expanded(
          child: _rows.isEmpty
              ? OfficeStatus(
                  loading: _loading,
                  failed: _failed,
                  emptyText: t('لا سجلّ بعد', 'Nothing logged yet'),
                  onRetry: _load,
                )
              : Opacity(
                  opacity: _loading ? ManagerLayout.staleOpacity : 1,
                  child: SingleChildScrollView(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      context.space.comfortable,
                      0,
                      context.space.comfortable,
                      context.space.section,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        OfficeList(
                          rows: <Widget>[
                            for (final ActivityRow r in _rows)
                              _ActivityTile(row: r),
                          ],
                        ),
                        if (_next != null) ...<Widget>[
                          SizedBox(height: context.space.base),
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
                      ],
                    ),
                  ),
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
    return Padding(
      padding: EdgeInsetsDirectional.all(context.space.base),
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
