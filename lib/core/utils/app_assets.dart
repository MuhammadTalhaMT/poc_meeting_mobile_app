/// App Assets - Centralized asset path management
class AppAssets {
  // Private constructor to prevent instantiation
  AppAssets._();

  // Logo assets
  static const String logoLight = 'assets/images/logo_light.png';
  static const String logoDark = 'assets/images/logo_dark.png';
  static const String logoIconLight = 'assets/images/logo_icon_light.png';
  static const String logoIconDark = 'assets/images/logo_icon_dark.png';

  // Splash assets
  static const String splashLogo = 'assets/images/splash/logo.png';

  /// Get the appropriate logo based on theme brightness
  static String getLogo(bool isDarkMode) {
    return isDarkMode ? logoLight : logoDark;
  }

  /// Get the appropriate icon logo based on theme brightness
  static String getLogoIcon(bool isDarkMode) {
    return isDarkMode ? logoIconLight : logoIconDark;
  }
}

