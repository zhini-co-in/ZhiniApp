class ApiConfig {
  static const String baseUrl = 'https://zhini.atom8itsolutions.com'; 
  //static const String baseUrl = 'https://crucial-purifier-canopener.ngrok-free.dev';
  //static const String baseUrl = 'http://192.168.1.6:5000';


  static const String productSubmitUrl = '$baseUrl/product/submit';
  static const String submissionSearchUrl = '$baseUrl/product/search';
  static const String serviceLocatorUrl = '$baseUrl/service/service';
  static const String memberAddUrl = '$baseUrl/product/member'; // 👈 ADDED

  // RESTORED + CHANGED: +91 mattum strip, foreign number '+' ode appadiye irukkum
  static String stripCountryCode(String phone) {
    final p = phone.trim();
    return p.startsWith('+91') ? p.substring(3).trim() : p;
  }

  static String submissionSearchWith(String phone, {String? homeId}) {
    final q = StringBuffer(
        '$submissionSearchUrl?mobile=${Uri.encodeQueryComponent(phone)}');
    if (homeId != null) q.write('&homeId=${Uri.encodeQueryComponent(homeId)}');
    return q.toString();
  }
  static String get aiAssistUrl => '$baseUrl/product/ai';
  static const String homeServicesUrl = '$baseUrl/service/service';
  // existing pattern la irukura maari, homeId ah path la pass pannum
  static String homeUpdateUrl(String homeId) {
  if (homeId.isEmpty) {
    throw Exception('Home ID cannot be empty');
  }
  return '$baseUrl/product/update/$homeId';
}
static String get mediaUploadUrl => '$baseUrl/product/submit'; // 👈 adjust path to match your actual route
static String memberDeleteUrl(String homeId) => '$baseUrl/product/delete/$homeId';
  static String productDeleteUrl(String homeId) => '$baseUrl/product/delete/$homeId';
  static String get commonDeleteUrl => '$baseUrl/product/delete';
  static String get createServiceProviderUrl => '$baseUrl/service/create-provider';

  // CHANGED: Uri.encodeQueryComponent
  static String getServiceProviderUrl(String mobileNumber) =>
    '$baseUrl/service/provider?mobile=${Uri.encodeQueryComponent(mobileNumber)}';

    // constants/api_config.dart
static String get updateEntityUrl => '$baseUrl/product/update';
static const String nearbyServiceUrl = '$baseUrl/service/service';
static const String createServiceTicketUrl = '$baseUrl/service/create-ticket';
static String get providerTicketsUrl => '$baseUrl/service/provider-tickets';
    static String get ticketRespondUrl => '$baseUrl/service/update-status';

    // CHANGED: Uri.encodeComponent
    // CHANGED: homeId optional query param
static String customerBillingUrl(String phone, {String? homeId}) {
  final base = '$baseUrl/service/billing/${Uri.encodeComponent(phone)}';
  if (homeId == null || homeId.isEmpty) return base;
  return '$base?homeId=${Uri.encodeQueryComponent(homeId)}';
}
    static String get createHomeUrl => '$baseUrl/product/home'; // adjust path if different on your backend
    static String deleteRoomUrl(String homeId) => '$baseUrl/product/delete-room/$homeId';
    static const String crashLogUrl = '$baseUrl/crash/add';
    static const String sessionSyncUrl = '$baseUrl/product/session';
    static String get updateProviderUrl => '$baseUrl/service/update-provider';
    static String get templateUrl => '$baseUrl/product/template';
    static String get bannersUrl => '$baseUrl/product/banners';   // route path-ku match pannunga
    static const String deleteAccountUrl = '$baseUrl/product/delete-account';
    static const String appFeedbackUrl = '$baseUrl/product/feedback';
    static String get rejectTicketUrl => '$baseUrl/service/reject-ticket';
    static String get appUpdateSkipUrl => '$baseUrl/crash/app-updateskip';
    static String get publishRentalUrl => '$baseUrl/rental/product';
    static String nearbyRentalUrl(String homeId, int radiusKm) =>
    '$baseUrl/rental/nearby?homeId=$homeId&radiusKm=$radiusKm';
    static String get rentalTemplateUrl => '$baseUrl/product/template/rentalv1';
    static String myRentalProductsUrl(String mobile) =>
    '$baseUrl/rental/my?mobile=$mobile';
    static String get createRentalOrderUrl => '$baseUrl/rental/create';
    static String ownerBookingsUrl(String mobile) =>
    '$baseUrl/rental/owner?ownerMobile=$mobile';
static String respondBookingUrl(String id) =>
    '$baseUrl/rental/$id/respond';
    static String renterBookingsUrl(String mobile) =>
    '$baseUrl/rental/renter?renterMobile=$mobile';
    static String verifyPickupUrl(String id) => '$baseUrl/rental/$id/verify-pickup';
static String verifyReturnUrl(String id) => '$baseUrl/rental/$id/verify-return';
static String rateBookingUrl(String id) => '$baseUrl/rental/$id/rate';
static String get submitRatingUrl => '$baseUrl/service/submit-rating';

}