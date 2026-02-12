import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

// Configure logger to show only warnings and errors in production
// In debug mode, show info and above
final logger = Logger(
  filter: ProductionFilter(), // Only logs in debug mode
  printer: PrettyPrinter(
    methodCount: 0, // Hide stack trace for cleaner logs
    errorMethodCount: 5, // Show stack trace only for errors
    lineLength: 120,
    colors: true,
    printEmojis: true,
    dateTimeFormat: DateTimeFormat.none,
  ),
  level: kDebugMode ? Level.info : Level.warning, // Info+ in debug, Warning+ in production
);
