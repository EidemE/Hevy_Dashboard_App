import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/routing/app_router.dart';
import 'features/import/providers/import_provider.dart';
import 'features/measurements/providers/measurement_provider.dart';
import 'l10n/app_localizations.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  await initializeDateFormatting('en_US', null);
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  StreamSubscription? _intentSubscription;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  late final ImportProvider _importProvider;
  late final MeasurementProvider _measurementProvider;
  DateTime? _lastScheduledImportDate;
  bool _webReminderShown = false;
  Timer? _webReminderTimer;
  static const Duration _importReminderDelay = Duration(days: 3);

  @override
  void initState() {
    super.initState();
    
    // Provider
    _importProvider = ImportProvider();
    _importProvider.addListener(_handleImportUpdates);
    
    // Load data then check for reminder
    _importProvider.loadSavedData().then((_) {
      _handleImportUpdates();
    });

    _measurementProvider = MeasurementProvider();
    // Les pesées alimentent la charge des exercices au poids du corps
    _measurementProvider.addListener(_handleMeasurementUpdates);
    _measurementProvider.loadSavedData();

    NotificationService.instance.init();
    
    // Lifecycle
    WidgetsBinding.instance.addObserver(this);

    // Sharing (mobile only)
    if (!kIsWeb) {
      _initializeSharing();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Pas de rechargement du stockage ici : le sélecteur de fichiers met l'app
    // en pause puis la reprend, ce qui rechargeait les anciennes données pendant
    // un import. Toutes les écritures passent par le provider, déjà à jour.
    if (state == AppLifecycleState.resumed) {
      final lastImport = _importProvider.lastImportDate;
      if (lastImport != null) _maybeShowWebReminder(lastImport);
    }
  }

  void _initializeSharing() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ReceiveSharingIntent.instance.getInitialMedia().then((List<SharedMediaFile> value) {
        if (value.isNotEmpty) {
          _handleSharedFiles(value);
        }
      }).catchError((err) {
        debugPrint("Erreur getInitialMedia: $err");
      });
    });

    _intentSubscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (List<SharedMediaFile> value) {
        _handleSharedFiles(value);
      },
      onError: (err) {
        debugPrint("Erreur lors de la réception du fichier: $err");
      },
    );
  }

  void _handleSharedFiles(List<SharedMediaFile> files) {
    if (files.isEmpty) return;

    final csvFile = files.firstWhere(
      (file) => file.path.toLowerCase().endsWith('.csv'),
      orElse: () => files.first,
    );

    // Partage consommé : ne pas le rejouer (hot restart, rattachement de l'activité)
    ReceiveSharingIntent.instance.reset();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Export de mesures (colonne "date") ou d'entraînements ("title", "start_time"...)
      if (await _isMeasurementCsv(csvFile.path)) {
        await _measurementProvider.importCsvFromPath(csvFile.path);
        navigatorKey.currentState?.pushReplacementNamed(AppRouter.measurements);
      } else {
        await _importProvider.importCsvFromPath(csvFile.path);
        navigatorKey.currentState?.pushReplacementNamed(AppRouter.import);
      }
    });
  }

  Future<bool> _isMeasurementCsv(String path) async {
    try {
      final String header = await File(path)
          .openRead(0, 512)
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      return header
          .replaceAll('﻿', '') // BOM éventuel
          .replaceAll('"', '')
          .trim()
          .toLowerCase()
          .startsWith('date,');
    } catch (_) {
      return false;
    }
  }

  void _handleMeasurementUpdates() {
    if (_measurementProvider.isLoading) return;
    _importProvider.setBodyMeasurements(_measurementProvider.data);
  }

  void _handleImportUpdates() {
    // Pendant un chargement/import, l'état est transitoire : sans ce garde-fou,
    // le démarrage annulait le rappel et effaçait le marqueur "déjà rappelé".
    if (_importProvider.isLoading) return;

    final lastImport = _importProvider.lastImportDate;

    if (lastImport == null) {
      _lastScheduledImportDate = null;
      _webReminderTimer?.cancel();
      _webReminderTimer = null;
      NotificationService.instance.cancelImportReminder();
      return;
    }

    if (_lastScheduledImportDate == null || !_isSameMoment(lastImport, _lastScheduledImportDate!)) {
      _lastScheduledImportDate = lastImport;
      _webReminderShown = false;
      _scheduleImportReminder(lastImport);
      _scheduleWebReminderTimer(lastImport);
    }

    _maybeShowWebReminder(lastImport);
  }

  void _scheduleWebReminderTimer(DateTime lastImport) {
    if (!kIsWeb) return;

    _webReminderTimer?.cancel();
    _webReminderTimer = null;

    final scheduledAt = lastImport.add(_importReminderDelay);
    final now = DateTime.now();

    if (scheduledAt.isBefore(now)) {
      // Already passed, show immediately
      _maybeShowWebReminder(lastImport);
    } else {
      // Schedule for later
      final delay = scheduledAt.difference(now);
      _webReminderTimer = Timer(delay, () {
        _maybeShowWebReminder(lastImport);
      });
    }
  }

  void _scheduleImportReminder(DateTime lastImport) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = navigatorKey.currentContext;
      if (context == null) return;

      final l10n = AppLocalizations.of(context);
      if (l10n == null) return;

      NotificationService.instance.scheduleImportReminder(
        lastImportDate: lastImport,
        title: l10n.importReminderTitle,
        body: l10n.importReminderBody,
        channelName: l10n.importReminderChannelName,
        channelDescription: l10n.importReminderChannelDescription,
      );
    });
  }

  void _maybeShowWebReminder(DateTime lastImport) {
    if (!kIsWeb || _webReminderShown) return;

    final elapsed = DateTime.now().difference(lastImport);
    if (elapsed < _importReminderDelay) return;

    final context = navigatorKey.currentContext;
    if (context == null) return;

    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;

    _webReminderShown = true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${l10n.importReminderTitle} ${l10n.importReminderBody}'),
        duration: const Duration(days: 365),
        action: SnackBarAction(
          label: '✕',
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  bool _isSameMoment(DateTime a, DateTime b) {
    return a.toUtc().isAtSameMomentAs(b.toUtc());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intentSubscription?.cancel();
    _webReminderTimer?.cancel();
    _importProvider.removeListener(_handleImportUpdates);
    _importProvider.dispose();
    _measurementProvider.removeListener(_handleMeasurementUpdates);
    _measurementProvider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ImportProvider>.value(value: _importProvider),
        ChangeNotifierProvider<MeasurementProvider>.value(value: _measurementProvider),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'Hevy Dashboard',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('en', ''),
          Locale('fr', ''),
        ],
        localeResolutionCallback: (locale, supportedLocales) {
          // Locale resolution
          if (locale == null) {
            return supportedLocales.first;
          }
          
          for (final supportedLocale in supportedLocales) {
            if (supportedLocale.languageCode == locale.languageCode) {
              return supportedLocale;
            }
          }
          
          return supportedLocales.first;
        },
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        initialRoute: AppRouter.dashboard,
        onGenerateRoute: AppRouter.generateRoute,
      ),
    );
  }
}
