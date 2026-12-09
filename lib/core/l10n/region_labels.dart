import '../../l10n/app_localizations.dart';
import '../money/currency.dart';
import '../region/country.dart';

/// Localized names for the lot region (UI language, not the lot country).
extension RegionLabels on AppLocalizations {
  String countryName(Country country) => switch (country) {
    Country.co => countryCo,
    Country.us => countryUs,
    Country.br => countryBr,
  };

  String currencyName(Currency currency) => switch (currency) {
    Currency.cop => currencyCop,
    Currency.usd => currencyUsd,
    Currency.brl => currencyBrl,
  };

  /// One `lot_region_status.lock_reasons` entry as a noun phrase.
  String lockReason(String reason) => switch (reason) {
    'sessions' => regionLockSessions,
    'shifts' => regionLockShifts,
    'passes' => regionLockPasses,
    'tariffs' => regionLockTariffs,
    'pricing_rules' => regionLockPricingRules,
    'merchants' => regionLockMerchants,
    'loyalty_rewards' => regionLockLoyaltyRewards,
    _ => reason,
  };
}
