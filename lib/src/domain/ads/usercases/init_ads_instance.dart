import 'dart:developer';

import 'package:google_mobile_ads/google_mobile_ads.dart';


abstract class InitAdsInstance {
  Future<void> call();
}

class InitGoogleAdMobImpl extends InitAdsInstance {
  @override
  Future<void> call() async {
    final result = await MobileAds.instance.initialize();
    log(result.toString());
  }
}
