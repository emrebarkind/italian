import 'package:flutter_riverpod/flutter_riverpod.dart';

enum Entitlement { tripPass, premium }

enum Checkout { purchased, cancelled, pending, failed }

abstract class Purchases {
  Future<void> identify(String uid);
  Future<Set<Entitlement>> active();
  Future<bool> restore();
  Future<Checkout> buy(String productId);
  void setTripDate(DateTime? date);
}

class NoopPurchases implements Purchases {
  @override
  Future<void> identify(String uid) async {}
  @override
  Future<Set<Entitlement>> active() async => {};
  @override
  Future<bool> restore() async => false;
  @override
  Future<Checkout> buy(String productId) async => Checkout.failed;
  @override
  void setTripDate(DateTime? date) {}
}

final purchasesProvider = Provider<Purchases>((ref) => NoopPurchases());
