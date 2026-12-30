import GoogleMobileAds
import SwiftUI

struct BannerContentView: View {
  let navigationTitle: String

  // [START add_banner_to_view]
  var body: some View {
    Spacer()
    // Request an anchored adaptive banner with a width of 375.
    let adSize = largeAnchoredAdaptiveBanner(width: 375)
    BannerViewContainer(adSize)
      .frame(width: adSize.size.width, height: adSize.size.height)
      // [START_EXCLUDE silent]
      .navigationTitle(navigationTitle)
    // [END_EXCLUDE]
  }
  // [END add_banner_to_view]
}

struct BannerContentView_Previews: PreviewProvider {
  static var previews: some View {
    BannerContentView(navigationTitle: "Banner")
  }
}

// [START create_banner_view]
struct BannerViewContainer: UIViewRepresentable {
  typealias UIViewType = BannerView
  let adSize: AdSize

  init(_ adSize: AdSize) {
    self.adSize = adSize
  }

  func makeUIView(context: Context) -> BannerView {
    let banner = BannerView(adSize: adSize)
    // [START load_ad]
#if DEBUG
      banner.adUnitID = "ca-app-pub-3940256099942544/2435281174"
#else
      banner.adUnitID = "ca-app-pub-7085395428398047/7482663563"
#endif
    banner.delegate = context.coordinator
    AdLog.banner.log("request")
    banner.load(Request())
    // [END load_ad]
    return banner
  }

  func updateUIView(_ uiView: BannerView, context: Context) {}

  func makeCoordinator() -> BannerCoordinator {
    return BannerCoordinator(self)
  }
  // [END create_banner_view]

  class BannerCoordinator: NSObject, BannerViewDelegate {

    let parent: BannerViewContainer

    init(_ parent: BannerViewContainer) {
      self.parent = parent
    }

    // MARK: - GADBannerViewDelegate methods

    func bannerViewDidRecordImpression(_ bannerView: BannerView) { AdLog.banner.log("impression") }
    func bannerViewDidRecordClick(_ bannerView: BannerView) { AdLog.banner.log("clicked") }

    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
      AdLog.banner.log("loaded")
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
      AdLog.banner.log("load_failed", error: error)
    }
  }
}
