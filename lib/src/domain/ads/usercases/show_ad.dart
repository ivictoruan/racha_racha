import 'dart:developer';

import 'package:google_mobile_ads/google_mobile_ads.dart';

abstract class ShowAd {
  Future<void> call();
}

class ShowGoogleAdMobAd extends ShowAd {
  @override
  Future<void> call() async {
    const adUnitIdProduction = "ca-app-pub-9834865584227529/9886672141";
    //? Utilize o  adUnitIdTest quando em ambiente local. NUNCA EM PRODUCAO.
    await InterstitialAd.load(
      adUnitId: adUnitIdProduction,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (InterstitialAd ad) {
          if (ad.responseInfo == null) return;

          ad.show();
        },
        onAdFailedToLoad: (LoadAdError error) {
          log('Ad failed to load with error: $error');
        },
      ),
    );
  }
}
