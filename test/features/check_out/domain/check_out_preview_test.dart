import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';

void main() {
  test('Success: parses the billing breakdown from the server', () {
    final preview = CheckOutPreview.fromJson(const {
      'session_id': 12,
      'amount': 22000,
      'has_pass': false,
      'elapsed_seconds': 3900,
      'day_hours': 2,
      'night_hours': 1,
      'days': 1,
      'hourly_rate': 2000,
      'nightly_rate': 8000,
      'daily_rate': 30000,
      'daily_cap_applied': true,
    });

    expect(preview.sessionId, 12);
    expect(preview.amount, 22000);
    expect(preview.elapsed, const Duration(hours: 1, minutes: 5));
    expect(preview.dayHours, 2);
    expect(preview.nightHours, 1);
    expect(preview.hourlyRate, 2000);
    expect(preview.nightlyRate, 8000);
    expect(preview.dailyCapApplied, isTrue);
  });

  test('Failure: a bare preview stays usable with zeroed components', () {
    final preview = CheckOutPreview.fromJson(const {
      'session_id': 7,
      'amount': 5000,
    });

    expect(preview.amount, 5000);
    expect(preview.elapsed, Duration.zero);
    expect(preview.dayHours, 0);
    expect(preview.hourlyRate, isNull);
    expect(preview.dailyCapApplied, isFalse);
  });

  test('Security: a monthly pass preview never reports a charge', () {
    final preview = CheckOutPreview.fromJson(const {
      'session_id': 9,
      'amount': 0,
      'has_pass': true,
      'elapsed_seconds': 600,
      'day_hours': 0,
      'night_hours': 0,
      'days': 0,
      'hourly_rate': null,
      'nightly_rate': null,
      'daily_rate': null,
      'daily_cap_applied': false,
    });

    expect(preview.hasPass, isTrue);
    expect(preview.amount, 0);
    expect(preview.dayHours, 0);
    expect(preview.hourlyRate, isNull);
  });

  group('lost ticket amount', () {
    test('Success: lost_ticket_amount is parsed in minor units', () {
      final preview = CheckOutPreview.fromJson(const {
        'session_id': 1,
        'amount': 6000,
        'lost_ticket_amount': 30000,
      });

      expect(preview.lostTicketAmount, 30000);
    });

    test('Failure: an older server without the key yields null', () {
      final preview = CheckOutPreview.fromJson(const {
        'session_id': 1,
        'amount': 6000,
      });

      expect(preview.lostTicketAmount, isNull);
    });

    test('Security: previews differing only in lost ticket amount differ', () {
      const a = CheckOutPreview(sessionId: 1, amount: 0, lostTicketAmount: 1);
      const b = CheckOutPreview(sessionId: 1, amount: 0, lostTicketAmount: 2);

      expect(a, isNot(b));
    });
  });

  test('Success: parses the online split and the desk due', () {
    final preview = CheckOutPreview.fromJson(const {
      'session_id': 12,
      'amount': 9000,
      'online_paid_amount': 6000,
      'online_paid_at': '2026-11-17T12:00:00.000Z',
      'grace_active': true,
      'grace_until': '2026-11-17T12:15:00.000Z',
      'amount_due': 0,
    });

    expect(preview.onlinePaidAmount, 6000);
    expect(preview.amountDue, 0);
    expect(preview.deskDue, 0);
    expect(preview.graceActive, isTrue);
    expect(preview.graceUntil, DateTime.parse('2026-11-17T12:15:00.000Z'));
  });

  test('Failure: an old server without amount_due falls back to the fare', () {
    final preview = CheckOutPreview.fromJson(const {
      'session_id': 7,
      'amount': 5000,
    });

    expect(preview.amountDue, isNull);
    expect(preview.deskDue, 5000);
    expect(preview.onlinePaidAmount, 0);
    expect(preview.graceActive, isFalse);
  });

  test('Success: the preview carries the merchant quote', () {
    final preview = CheckOutPreview.fromJson(const {
      'session_id': 7,
      'amount': 9000,
      'gross': 9000,
      'adjustments_total': 4500,
      'amount_due': 4500,
      'quote': {
        'session_id': 7,
        'base_amount': 9000,
        'gross': 9000,
        'adjustments': [
          {
            'type': 'merchant',
            'ref_id': 4,
            'label': 'Cafe Uno',
            'kind': 'percentage',
            'amount': 4500,
          },
        ],
        'adjustments_total': 4500,
        'discount_amount': 0,
        'amount_due': 4500,
      },
    });

    expect(preview.quote, isNotNull);
    expect(preview.quote!.adjustments.single.amount, 4500);
    expect(preview.deskDue, 4500);
  });

  group('desk balance of a lost ticket', () {
    test('Success: the server value wins', () {
      final preview = CheckOutPreview.fromJson(const {
        'session_id': 1,
        'amount': 10000,
        'online_paid_amount': 6000,
        'lost_ticket_amount': 20000,
        'lost_ticket_due': 13000,
      });

      expect(preview.lostTicketDeskDue, 13000);
    });

    test('Edge: a server without the key gets the same rule', () {
      CheckOutPreview parse({required int paid, required bool grace}) =>
          CheckOutPreview.fromJson({
            'session_id': 1,
            'amount': 10000,
            'online_paid_amount': paid,
            'grace_active': grace,
            'lost_ticket_amount': 20000,
          });

      expect(parse(paid: 0, grace: false).lostTicketDeskDue, 20000);
      expect(parse(paid: 6000, grace: false).lostTicketDeskDue, 14000);
      expect(parse(paid: 25000, grace: false).lostTicketDeskDue, 0);
      expect(parse(paid: 6000, grace: true).lostTicketDeskDue, 0);
    });

    test('Failure: without a lost-ticket amount the regular fare applies', () {
      final preview = CheckOutPreview.fromJson(const {
        'session_id': 1,
        'amount': 10000,
      });

      expect(preview.lostTicketDeskDue, 10000);
    });
  });
}
