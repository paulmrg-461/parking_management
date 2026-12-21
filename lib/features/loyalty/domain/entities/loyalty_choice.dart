/// The operator's redemption choice, stored before check-out.
enum LoyaltyChoice {
  redeem,
  skip,
  auto;

  String get wire => name;
}
