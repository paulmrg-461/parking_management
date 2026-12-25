import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
  ];

  /// Application name shown in the task switcher and login.
  ///
  /// In es, this message translates to:
  /// **'Parqueadero'**
  String get appTitle;

  /// No description provided for @actionClose.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get actionClose;

  /// No description provided for @activityCheckIn.
  ///
  /// In es, this message translates to:
  /// **'{actor} registró el ingreso de {plate}'**
  String activityCheckIn(String actor, String plate);

  /// No description provided for @activityCheckOut.
  ///
  /// In es, this message translates to:
  /// **'{actor} registró la salida de {plate} · Cobro: {amount}'**
  String activityCheckOut(String actor, String plate, String amount);

  /// No description provided for @activityCheckOutNoAmount.
  ///
  /// In es, this message translates to:
  /// **'{actor} registró la salida de {plate}'**
  String activityCheckOutNoAmount(String actor, String plate);

  /// No description provided for @actionCancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar'**
  String get actionCancel;

  /// No description provided for @actionSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get actionSave;

  /// No description provided for @actionCreate.
  ///
  /// In es, this message translates to:
  /// **'Crear'**
  String get actionCreate;

  /// No description provided for @actionDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar'**
  String get actionDelete;

  /// No description provided for @actionRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get actionRetry;

  /// No description provided for @actionUndo.
  ///
  /// In es, this message translates to:
  /// **'Deshacer'**
  String get actionUndo;

  /// No description provided for @actionDone.
  ///
  /// In es, this message translates to:
  /// **'Listo'**
  String get actionDone;

  /// No description provided for @actionLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más'**
  String get actionLoadMore;

  /// No description provided for @actionConfirm.
  ///
  /// In es, this message translates to:
  /// **'Confirmar'**
  String get actionConfirm;

  /// No description provided for @actionEdit.
  ///
  /// In es, this message translates to:
  /// **'Editar'**
  String get actionEdit;

  /// No description provided for @themeMode.
  ///
  /// In es, this message translates to:
  /// **'Apariencia'**
  String get themeMode;

  /// No description provided for @themeSystem.
  ///
  /// In es, this message translates to:
  /// **'Sistema'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In es, this message translates to:
  /// **'Claro'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In es, this message translates to:
  /// **'Oscuro'**
  String get themeDark;

  /// No description provided for @actionLogout.
  ///
  /// In es, this message translates to:
  /// **'Cerrar sesión'**
  String get actionLogout;

  /// No description provided for @loading.
  ///
  /// In es, this message translates to:
  /// **'Cargando'**
  String get loading;

  /// No description provided for @fieldRequired.
  ///
  /// In es, this message translates to:
  /// **'Campo obligatorio'**
  String get fieldRequired;

  /// No description provided for @notAvailable.
  ///
  /// In es, this message translates to:
  /// **'—'**
  String get notAvailable;

  /// No description provided for @errorNetwork.
  ///
  /// In es, this message translates to:
  /// **'No hay conexión con el servidor'**
  String get errorNetwork;

  /// No description provided for @errorServer.
  ///
  /// In es, this message translates to:
  /// **'El servidor no está disponible. Intenta de nuevo en un momento'**
  String get errorServer;

  /// No description provided for @errorAuth.
  ///
  /// In es, this message translates to:
  /// **'Usuario o PIN incorrectos'**
  String get errorAuth;

  /// No description provided for @errorForbidden.
  ///
  /// In es, this message translates to:
  /// **'No tienes permiso para realizar esta acción'**
  String get errorForbidden;

  /// No description provided for @errorSessionExpired.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión expiró. Vuelve a iniciar sesión'**
  String get errorSessionExpired;

  /// No description provided for @errorStorage.
  ///
  /// In es, this message translates to:
  /// **'No se pudo guardar la información en el dispositivo'**
  String get errorStorage;

  /// No description provided for @evidenceGateTitle.
  ///
  /// In es, this message translates to:
  /// **'Ingresa la placa para ver las evidencias'**
  String get evidenceGateTitle;

  /// No description provided for @evidenceGateHint.
  ///
  /// In es, this message translates to:
  /// **'La placa impresa en el recibo es la clave de acceso.'**
  String get evidenceGateHint;

  /// No description provided for @evidenceUnlock.
  ///
  /// In es, this message translates to:
  /// **'Ver evidencias'**
  String get evidenceUnlock;

  /// No description provided for @policiesTitle.
  ///
  /// In es, this message translates to:
  /// **'Políticas y contrato'**
  String get policiesTitle;

  /// No description provided for @bookingTitle.
  ///
  /// In es, this message translates to:
  /// **'Reserva tu espacio'**
  String get bookingTitle;

  /// No description provided for @bookingSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Elige el tipo de vehículo y asegura tu cupo en segundos.'**
  String get bookingSubtitle;

  /// No description provided for @bookingOnline.
  ///
  /// In es, this message translates to:
  /// **'Reserva en línea'**
  String get bookingOnline;

  /// No description provided for @bookingSectionAvailability.
  ///
  /// In es, this message translates to:
  /// **'Disponibilidad ahora'**
  String get bookingSectionAvailability;

  /// No description provided for @bookingSectionHint.
  ///
  /// In es, this message translates to:
  /// **'Datos en tiempo real del parqueadero'**
  String get bookingSectionHint;

  /// No description provided for @bookingRefresh.
  ///
  /// In es, this message translates to:
  /// **'Actualizar disponibilidad'**
  String get bookingRefresh;

  /// No description provided for @bookingAvailable.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{1 disponible} other{{count} disponibles}}'**
  String bookingAvailable(int count);

  /// No description provided for @bookingFull.
  ///
  /// In es, this message translates to:
  /// **'Completo'**
  String get bookingFull;

  /// No description provided for @bookingUnlimited.
  ///
  /// In es, this message translates to:
  /// **'Sin límite'**
  String get bookingUnlimited;

  /// No description provided for @bookingNoSpaceTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay cupo en este momento'**
  String get bookingNoSpaceTitle;

  /// No description provided for @bookingNoSpaceHint.
  ///
  /// In es, this message translates to:
  /// **'Se acaba de llenar. Puedes llamar al parqueadero o volver a intentar en unos minutos.'**
  String get bookingNoSpaceHint;

  /// No description provided for @bookingFromPrice.
  ///
  /// In es, this message translates to:
  /// **'Desde {price}/hora'**
  String bookingFromPrice(String price);

  /// No description provided for @bookingPriceUndefined.
  ///
  /// In es, this message translates to:
  /// **'Tarifa en recepción'**
  String get bookingPriceUndefined;

  /// No description provided for @bookingSelectCategory.
  ///
  /// In es, this message translates to:
  /// **'Elige un tipo de vehículo'**
  String get bookingSelectCategory;

  /// No description provided for @bookingFormTitle.
  ///
  /// In es, this message translates to:
  /// **'Tus datos'**
  String get bookingFormTitle;

  /// No description provided for @bookingPhone.
  ///
  /// In es, this message translates to:
  /// **'Celular'**
  String get bookingPhone;

  /// No description provided for @bookingPhoneHint.
  ///
  /// In es, this message translates to:
  /// **'300 000 0000'**
  String get bookingPhoneHint;

  /// No description provided for @bookingName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get bookingName;

  /// No description provided for @bookingDuration.
  ///
  /// In es, this message translates to:
  /// **'¿Cuánto tiempo necesitas?'**
  String get bookingDuration;

  /// No description provided for @bookingDurationHours.
  ///
  /// In es, this message translates to:
  /// **'{hours} h'**
  String bookingDurationHours(int hours);

  /// No description provided for @bookingSubmit.
  ///
  /// In es, this message translates to:
  /// **'Reservar espacio'**
  String get bookingSubmit;

  /// No description provided for @bookingSubmitting.
  ///
  /// In es, this message translates to:
  /// **'Reservando…'**
  String get bookingSubmitting;

  /// No description provided for @bookingLegal.
  ///
  /// In es, this message translates to:
  /// **'Al reservar aceptas las políticas y el contrato del parqueadero.'**
  String get bookingLegal;

  /// No description provided for @bookingPolicies.
  ///
  /// In es, this message translates to:
  /// **'Ver políticas'**
  String get bookingPolicies;

  /// No description provided for @bookingSuccessTitle.
  ///
  /// In es, this message translates to:
  /// **'¡Reserva confirmada!'**
  String get bookingSuccessTitle;

  /// No description provided for @bookingSuccessHint.
  ///
  /// In es, this message translates to:
  /// **'Muestra este código al llegar al parqueadero.'**
  String get bookingSuccessHint;

  /// No description provided for @bookingCode.
  ///
  /// In es, this message translates to:
  /// **'Código de reserva'**
  String get bookingCode;

  /// No description provided for @bookingPlateDetail.
  ///
  /// In es, this message translates to:
  /// **'Placa'**
  String get bookingPlateDetail;

  /// No description provided for @bookingCategoryDetail.
  ///
  /// In es, this message translates to:
  /// **'Tipo'**
  String get bookingCategoryDetail;

  /// No description provided for @bookingUntil.
  ///
  /// In es, this message translates to:
  /// **'Válida hasta'**
  String get bookingUntil;

  /// No description provided for @bookingAddress.
  ///
  /// In es, this message translates to:
  /// **'Dirección'**
  String get bookingAddress;

  /// No description provided for @bookingAnother.
  ///
  /// In es, this message translates to:
  /// **'Hacer otra reserva'**
  String get bookingAnother;

  /// No description provided for @bookingLookupTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Ya reservaste?'**
  String get bookingLookupTitle;

  /// No description provided for @bookingLookupHint.
  ///
  /// In es, this message translates to:
  /// **'Consulta o cancela con el código y el celular de tu reserva.'**
  String get bookingLookupHint;

  /// No description provided for @bookingLookupCode.
  ///
  /// In es, this message translates to:
  /// **'Código'**
  String get bookingLookupCode;

  /// No description provided for @bookingLookupPhone.
  ///
  /// In es, this message translates to:
  /// **'Celular'**
  String get bookingLookupPhone;

  /// No description provided for @bookingLookupAction.
  ///
  /// In es, this message translates to:
  /// **'Consultar reserva'**
  String get bookingLookupAction;

  /// No description provided for @bookingLookupChecking.
  ///
  /// In es, this message translates to:
  /// **'Buscando…'**
  String get bookingLookupChecking;

  /// No description provided for @bookingLookupInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe el código y un celular válido.'**
  String get bookingLookupInvalid;

  /// No description provided for @bookingLookupNotFound.
  ///
  /// In es, this message translates to:
  /// **'No encontramos una reserva activa con esos datos. Revisa el código y el celular.'**
  String get bookingLookupNotFound;

  /// No description provided for @bookingLookupFound.
  ///
  /// In es, this message translates to:
  /// **'Reserva de {plate}'**
  String bookingLookupFound(String plate);

  /// No description provided for @bookingCancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar reserva'**
  String get bookingCancel;

  /// No description provided for @bookingCancelTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cancelar tu reserva?'**
  String get bookingCancelTitle;

  /// No description provided for @bookingCancelBody.
  ///
  /// In es, this message translates to:
  /// **'Se liberará el cupo de {plate}. Esta acción no se puede deshacer.'**
  String bookingCancelBody(String plate);

  /// No description provided for @bookingCancelledTitle.
  ///
  /// In es, this message translates to:
  /// **'Reserva cancelada'**
  String get bookingCancelledTitle;

  /// No description provided for @bookingCancelledHint.
  ///
  /// In es, this message translates to:
  /// **'El cupo volvió a quedar disponible. Gracias por avisar.'**
  String get bookingCancelledHint;

  /// No description provided for @bookingErrorNotFound.
  ///
  /// In es, this message translates to:
  /// **'No encontramos esa reserva. Revisa el código o llama al parqueadero.'**
  String get bookingErrorNotFound;

  /// No description provided for @bookingCall.
  ///
  /// In es, this message translates to:
  /// **'Llamar'**
  String get bookingCall;

  /// No description provided for @bookingWhatsApp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp'**
  String get bookingWhatsApp;

  /// No description provided for @bookingWhatsAppMessage.
  ///
  /// In es, this message translates to:
  /// **'Hola, tengo una reserva en {lot}.'**
  String bookingWhatsAppMessage(String lot);

  /// No description provided for @bookingEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay tipos de vehículo configurados. Llama al parqueadero.'**
  String get bookingEmpty;

  /// No description provided for @bookingFooter.
  ///
  /// In es, this message translates to:
  /// **'Reserva sujeta a disponibilidad. Si no puedes asistir, avísanos.'**
  String get bookingFooter;

  /// No description provided for @bookingErrorFull.
  ///
  /// In es, this message translates to:
  /// **'Ese tipo de vehículo ya no tiene espacio. Elige otro o intenta más tarde.'**
  String get bookingErrorFull;

  /// No description provided for @bookingErrorExists.
  ///
  /// In es, this message translates to:
  /// **'Ya tienes una reserva activa para esta placa.'**
  String get bookingErrorExists;

  /// No description provided for @bookingErrorLimit.
  ///
  /// In es, this message translates to:
  /// **'Alcanzaste el límite de reservas para este teléfono.'**
  String get bookingErrorLimit;

  /// No description provided for @bookingErrorInside.
  ///
  /// In es, this message translates to:
  /// **'Este vehículo ya está dentro del parqueadero.'**
  String get bookingErrorInside;

  /// No description provided for @bookingErrorWindow.
  ///
  /// In es, this message translates to:
  /// **'La hora de la reserva no es válida.'**
  String get bookingErrorWindow;

  /// No description provided for @bookingErrorPhone.
  ///
  /// In es, this message translates to:
  /// **'Ingresa un celular válido de 10 dígitos (empieza por 3).'**
  String get bookingErrorPhone;

  /// No description provided for @bookingErrorName.
  ///
  /// In es, this message translates to:
  /// **'Ingresa tu nombre.'**
  String get bookingErrorName;

  /// No description provided for @bookingErrorPlate.
  ///
  /// In es, this message translates to:
  /// **'Ingresa una placa válida.'**
  String get bookingErrorPlate;

  /// No description provided for @bookingErrorLot.
  ///
  /// In es, this message translates to:
  /// **'No encontramos este parqueadero.'**
  String get bookingErrorLot;

  /// No description provided for @bookingCaptchaLabel.
  ///
  /// In es, this message translates to:
  /// **'Verificación de seguridad'**
  String get bookingCaptchaLabel;

  /// No description provided for @bookingCaptchaPending.
  ///
  /// In es, this message translates to:
  /// **'Completa la verificación de seguridad para reservar.'**
  String get bookingCaptchaPending;

  /// No description provided for @bookingCaptchaExpired.
  ///
  /// In es, this message translates to:
  /// **'La verificación venció. Complétala de nuevo.'**
  String get bookingCaptchaExpired;

  /// No description provided for @bookingCaptchaFailed.
  ///
  /// In es, this message translates to:
  /// **'No pudimos verificar que eres una persona. Inténtalo de nuevo.'**
  String get bookingCaptchaFailed;

  /// No description provided for @bookingCaptchaUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La verificación de seguridad no está disponible en este momento. Intenta en unos minutos o llama al parqueadero.'**
  String get bookingCaptchaUnavailable;

  /// No description provided for @bookingCaptchaRequired.
  ///
  /// In es, this message translates to:
  /// **'Este parqueadero pide una verificación de seguridad para reservar en línea. Recarga la página o llama al parqueadero.'**
  String get bookingCaptchaRequired;

  /// No description provided for @bookingErrorThrottled.
  ///
  /// In es, this message translates to:
  /// **'Hay muchas reservas en línea en este momento. Intenta en unos minutos o llama al parqueadero.'**
  String get bookingErrorThrottled;

  /// No description provided for @policiesInvalid.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar las políticas de este parqueadero.'**
  String get policiesInvalid;

  /// No description provided for @policiesEmpty.
  ///
  /// In es, this message translates to:
  /// **'Este parqueadero aún no publicó sus políticas.'**
  String get policiesEmpty;

  /// No description provided for @policiesHelp.
  ///
  /// In es, this message translates to:
  /// **'Al ingresar el vehículo aceptas estas políticas. Si tienes dudas, contacta al parqueadero.'**
  String get policiesHelp;

  /// No description provided for @evidenceOpenPolicies.
  ///
  /// In es, this message translates to:
  /// **'Ver políticas y contrato del parqueadero'**
  String get evidenceOpenPolicies;

  /// No description provided for @evidenceTitle.
  ///
  /// In es, this message translates to:
  /// **'Evidencias del vehículo'**
  String get evidenceTitle;

  /// No description provided for @evidenceInvalid.
  ///
  /// In es, this message translates to:
  /// **'Este enlace no es válido o la placa no coincide.'**
  String get evidenceInvalid;

  /// No description provided for @evidenceKey.
  ///
  /// In es, this message translates to:
  /// **'Clave de acceso: {plate}'**
  String evidenceKey(String plate);

  /// No description provided for @evidenceEntry.
  ///
  /// In es, this message translates to:
  /// **'Ingreso: {when}'**
  String evidenceEntry(String when);

  /// No description provided for @evidenceEmpty.
  ///
  /// In es, this message translates to:
  /// **'Este ingreso no tiene fotos ni videos.'**
  String get evidenceEmpty;

  /// No description provided for @evidenceNoPhotos.
  ///
  /// In es, this message translates to:
  /// **'Sin fotos.'**
  String get evidenceNoPhotos;

  /// No description provided for @publicEvidenceEntry.
  ///
  /// In es, this message translates to:
  /// **'Fotos de entrada'**
  String get publicEvidenceEntry;

  /// No description provided for @publicEvidenceExit.
  ///
  /// In es, this message translates to:
  /// **'Fotos de salida'**
  String get publicEvidenceExit;

  /// No description provided for @evidencePhotos.
  ///
  /// In es, this message translates to:
  /// **'Fotos ({count})'**
  String evidencePhotos(int count);

  /// No description provided for @evidenceVideos.
  ///
  /// In es, this message translates to:
  /// **'Videos ({count})'**
  String evidenceVideos(int count);

  /// No description provided for @evidencePlayVideo.
  ///
  /// In es, this message translates to:
  /// **'Ver video'**
  String get evidencePlayVideo;

  /// No description provided for @evidenceHelp.
  ///
  /// In es, this message translates to:
  /// **'Comparte este enlace solo con el propietario del vehículo. Las evidencias se eliminan según la retención del parqueadero.'**
  String get evidenceHelp;

  /// No description provided for @errorUnknown.
  ///
  /// In es, this message translates to:
  /// **'Ocurrió un error inesperado'**
  String get errorUnknown;

  /// No description provided for @errorRateLimited.
  ///
  /// In es, this message translates to:
  /// **'Demasiados intentos. Intenta de nuevo en {minutes} min'**
  String errorRateLimited(int minutes);

  /// No description provided for @errorTooManyAttempts.
  ///
  /// In es, this message translates to:
  /// **'Demasiados intentos. Intenta más tarde'**
  String get errorTooManyAttempts;

  /// No description provided for @errorNotFound.
  ///
  /// In es, this message translates to:
  /// **'No se encontró el registro'**
  String get errorNotFound;

  /// No description provided for @errorConflict.
  ///
  /// In es, this message translates to:
  /// **'La operación entra en conflicto con los datos actuales'**
  String get errorConflict;

  /// No description provided for @errorInvalidData.
  ///
  /// In es, this message translates to:
  /// **'Los datos enviados no son válidos'**
  String get errorInvalidData;

  /// No description provided for @errorVehicleNotFound.
  ///
  /// In es, this message translates to:
  /// **'Vehículo no encontrado'**
  String get errorVehicleNotFound;

  /// No description provided for @errorCategoryNotFound.
  ///
  /// In es, this message translates to:
  /// **'Categoría no encontrada'**
  String get errorCategoryNotFound;

  /// No description provided for @errorTariffNotFound.
  ///
  /// In es, this message translates to:
  /// **'Tarifa no encontrada'**
  String get errorTariffNotFound;

  /// No description provided for @errorUserNotFound.
  ///
  /// In es, this message translates to:
  /// **'Usuario no encontrado'**
  String get errorUserNotFound;

  /// No description provided for @errorMonthlyPassNotFound.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad no encontrada'**
  String get errorMonthlyPassNotFound;

  /// No description provided for @errorSessionNotFound.
  ///
  /// In es, this message translates to:
  /// **'La entrada ya no existe'**
  String get errorSessionNotFound;

  /// No description provided for @errorMissingHourlyTariff.
  ///
  /// In es, this message translates to:
  /// **'La categoría no tiene tarifa por hora configurada'**
  String get errorMissingHourlyTariff;

  /// No description provided for @errorDuplicateOpenSession.
  ///
  /// In es, this message translates to:
  /// **'Este vehículo ya está dentro del parqueadero'**
  String get errorDuplicateOpenSession;

  /// No description provided for @errorDuplicatePlate.
  ///
  /// In es, this message translates to:
  /// **'Ya existe un vehículo con esa placa'**
  String get errorDuplicatePlate;

  /// No description provided for @errorVehicleNotInLot.
  ///
  /// In es, this message translates to:
  /// **'Esa placa ya está registrada, pero no en este parqueadero. Aparecerá aquí con su primer ingreso o reserva.'**
  String get errorVehicleNotInLot;

  /// No description provided for @errorVehicleDelete.
  ///
  /// In es, this message translates to:
  /// **'Los vehículos se comparten entre parqueaderos y conservan su historial, por eso no se eliminan. Descarta este cambio.'**
  String get errorVehicleDelete;

  /// No description provided for @errorDuplicateCategory.
  ///
  /// In es, this message translates to:
  /// **'Ya existe una categoría con ese nombre'**
  String get errorDuplicateCategory;

  /// No description provided for @errorDuplicateUsername.
  ///
  /// In es, this message translates to:
  /// **'Ese nombre de usuario ya existe'**
  String get errorDuplicateUsername;

  /// No description provided for @errorLostTicketPassMethod.
  ///
  /// In es, this message translates to:
  /// **'Un tiquete perdido no se puede cobrar con mensualidad; elige otro medio de pago'**
  String get errorLostTicketPassMethod;

  /// No description provided for @errorInvalidEntryTime.
  ///
  /// In es, this message translates to:
  /// **'La hora de entrada es demasiado antigua o está en el futuro; revisa la fecha y la hora del dispositivo y registra la entrada de nuevo'**
  String get errorInvalidEntryTime;

  /// No description provided for @errorStaleExitTime.
  ///
  /// In es, this message translates to:
  /// **'Esta salida se registró sin conexión hace más de 12 horas y no se puede sincronizar; regístrala de nuevo'**
  String get errorStaleExitTime;

  /// No description provided for @errorEvidenceNotFound.
  ///
  /// In es, this message translates to:
  /// **'No se encontraron las fotos de evidencia; tómalas de nuevo'**
  String get errorEvidenceNotFound;

  /// No description provided for @errorEvidenceAlreadyUsed.
  ///
  /// In es, this message translates to:
  /// **'Estas fotos de evidencia ya se usaron en otra entrada; tómalas de nuevo'**
  String get errorEvidenceAlreadyUsed;

  /// No description provided for @errorSessionAlreadyClosed.
  ///
  /// In es, this message translates to:
  /// **'Esta salida ya fue registrada'**
  String get errorSessionAlreadyClosed;

  /// No description provided for @errorVehicleNotRegistered.
  ///
  /// In es, this message translates to:
  /// **'Vehículo nuevo: selecciona una categoría'**
  String get errorVehicleNotRegistered;

  /// No description provided for @errorInvalidPlate.
  ///
  /// In es, this message translates to:
  /// **'La placa no es válida'**
  String get errorInvalidPlate;

  /// No description provided for @gateEventResolved.
  ///
  /// In es, this message translates to:
  /// **'Ese evento ya fue resuelto'**
  String get gateEventResolved;

  /// No description provided for @gateEventKind.
  ///
  /// In es, this message translates to:
  /// **'Ese evento no es una entrada'**
  String get gateEventKind;

  /// No description provided for @gateNoSystemOperator.
  ///
  /// In es, this message translates to:
  /// **'Configura un operador del sistema en la cámara de placas'**
  String get gateNoSystemOperator;

  /// No description provided for @errorInvalidPhoto.
  ///
  /// In es, this message translates to:
  /// **'Las fotos deben ser imágenes JPEG o PNG'**
  String get errorInvalidPhoto;

  /// No description provided for @errorPhotoTooLarge.
  ///
  /// In es, this message translates to:
  /// **'Cada foto debe pesar 5 MB o menos'**
  String get errorPhotoTooLarge;

  /// No description provided for @errorTooManyPhotos.
  ///
  /// In es, this message translates to:
  /// **'Superaste el máximo de fotos por entrada'**
  String get errorTooManyPhotos;

  /// No description provided for @errorAdminRequired.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador puede hacer esto'**
  String get errorAdminRequired;

  /// No description provided for @errorPlatformAdminRequired.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador de la plataforma puede hacer esto'**
  String get errorPlatformAdminRequired;

  /// No description provided for @errorIdempotency.
  ///
  /// In es, this message translates to:
  /// **'Esta operación ya se había enviado'**
  String get errorIdempotency;

  /// No description provided for @errorIdempotencyReused.
  ///
  /// In es, this message translates to:
  /// **'Esta operación ya se registró con otros datos. Revisa el registro antes de intentarlo de nuevo'**
  String get errorIdempotencyReused;

  /// No description provided for @errorEmptyPlate.
  ///
  /// In es, this message translates to:
  /// **'Ingresa la placa'**
  String get errorEmptyPlate;

  /// No description provided for @errorOcrNoText.
  ///
  /// In es, this message translates to:
  /// **'No se pudo leer la placa en la foto'**
  String get errorOcrNoText;

  /// No description provided for @errorScanUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El escaneo de placas no está disponible aquí'**
  String get errorScanUnavailable;

  /// No description provided for @errorPendingSyncCheckOut.
  ///
  /// In es, this message translates to:
  /// **'Esta entrada aún no se ha sincronizado. Intenta cuando haya conexión'**
  String get errorPendingSyncCheckOut;

  /// No description provided for @errorMissingPendingPhoto.
  ///
  /// In es, this message translates to:
  /// **'Falta una foto de evidencia en cola'**
  String get errorMissingPendingPhoto;

  /// No description provided for @deferredLoadError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo cargar esta sección'**
  String get deferredLoadError;

  /// No description provided for @offlineBanner.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión. Los cambios se guardan y se sincronizarán al reconectar'**
  String get offlineBanner;

  /// No description provided for @syncPendingTooltip.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{1 cambio pendiente de sincronizar} other{{count} cambios pendientes de sincronizar}}'**
  String syncPendingTooltip(int count);

  /// No description provided for @syncPendingWithErrors.
  ///
  /// In es, this message translates to:
  /// **'{base} ({errors} con error)'**
  String syncPendingWithErrors(String base, int errors);

  /// No description provided for @syncSheetTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambios sin sincronizar'**
  String get syncSheetTitle;

  /// No description provided for @syncNow.
  ///
  /// In es, this message translates to:
  /// **'Reintentar ahora'**
  String get syncNow;

  /// No description provided for @syncConflicts.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{1 conflicto por resolver} other{{count} conflictos por resolver}}'**
  String syncConflicts(int count);

  /// No description provided for @syncConflictTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambio en conflicto'**
  String get syncConflictTitle;

  /// No description provided for @syncConflictHint.
  ///
  /// In es, this message translates to:
  /// **'Otra persona cambió este registro mientras lo editabas.'**
  String get syncConflictHint;

  /// No description provided for @syncKeepMine.
  ///
  /// In es, this message translates to:
  /// **'Quedarme con lo mío'**
  String get syncKeepMine;

  /// No description provided for @syncKeepTheirs.
  ///
  /// In es, this message translates to:
  /// **'Quedarme con lo del servidor'**
  String get syncKeepTheirs;

  /// No description provided for @conflictTitle.
  ///
  /// In es, this message translates to:
  /// **'Resolver conflicto'**
  String get conflictTitle;

  /// No description provided for @syncConflictSection.
  ///
  /// In es, this message translates to:
  /// **'Requieren tu decisión'**
  String get syncConflictSection;

  /// No description provided for @syncConflictTileSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Otra persona cambió este registro.'**
  String get syncConflictTileSubtitle;

  /// No description provided for @conflictIntro.
  ///
  /// In es, this message translates to:
  /// **'Tus cambios sin conexión chocan con cambios de otra persona.'**
  String get conflictIntro;

  /// No description provided for @conflictColumnBase.
  ///
  /// In es, this message translates to:
  /// **'Antes'**
  String get conflictColumnBase;

  /// No description provided for @conflictColumnMine.
  ///
  /// In es, this message translates to:
  /// **'Mío'**
  String get conflictColumnMine;

  /// No description provided for @conflictColumnTheirs.
  ///
  /// In es, this message translates to:
  /// **'Del servidor'**
  String get conflictColumnTheirs;

  /// No description provided for @conflictAutoMerged.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{} =1{1 cambio sin choque se aplicará solo.} other{{count} cambios sin choque se aplicarán solos.}}'**
  String conflictAutoMerged(int count);

  /// No description provided for @conflictPickEach.
  ///
  /// In es, this message translates to:
  /// **'Elige un valor para cada campo.'**
  String get conflictPickEach;

  /// No description provided for @conflictApply.
  ///
  /// In es, this message translates to:
  /// **'Aplicar selección'**
  String get conflictApply;

  /// No description provided for @conflictDeletedTitle.
  ///
  /// In es, this message translates to:
  /// **'Otra persona eliminó este registro.'**
  String get conflictDeletedTitle;

  /// No description provided for @conflictDeletedBody.
  ///
  /// In es, this message translates to:
  /// **'Tus cambios no se pueden aplicar. Puedes aceptar la eliminación y volver a ingresarlos si hace falta.'**
  String get conflictDeletedBody;

  /// No description provided for @conflictAcceptDeletion.
  ///
  /// In es, this message translates to:
  /// **'Aceptar la eliminación'**
  String get conflictAcceptDeletion;

  /// No description provided for @conflictEditedTitle.
  ///
  /// In es, this message translates to:
  /// **'Otra persona editó este registro mientras lo eliminabas.'**
  String get conflictEditedTitle;

  /// No description provided for @conflictKeepDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar de todos modos'**
  String get conflictKeepDelete;

  /// No description provided for @conflictKeepRecord.
  ///
  /// In es, this message translates to:
  /// **'Conservar el registro'**
  String get conflictKeepRecord;

  /// No description provided for @conflictAgain.
  ///
  /// In es, this message translates to:
  /// **'El registro cambió de nuevo. Revisa los valores actuales.'**
  String get conflictAgain;

  /// No description provided for @conflictEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay conflictos pendientes.'**
  String get conflictEmpty;

  /// No description provided for @conflictNone.
  ///
  /// In es, this message translates to:
  /// **'Sin valor'**
  String get conflictNone;

  /// No description provided for @cfYes.
  ///
  /// In es, this message translates to:
  /// **'Sí'**
  String get cfYes;

  /// No description provided for @cfNo.
  ///
  /// In es, this message translates to:
  /// **'No'**
  String get cfNo;

  /// No description provided for @waitlistJoinTitle.
  ///
  /// In es, this message translates to:
  /// **'Lista de espera'**
  String get waitlistJoinTitle;

  /// No description provided for @waitlistJoinHint.
  ///
  /// In es, this message translates to:
  /// **'Estamos llenos. Déjanos tus datos y te avisamos cuando se libere un cupo.'**
  String get waitlistJoinHint;

  /// No description provided for @waitlistJoinAction.
  ///
  /// In es, this message translates to:
  /// **'Unirme a la lista de espera'**
  String get waitlistJoinAction;

  /// No description provided for @waitlistWaitFor.
  ///
  /// In es, this message translates to:
  /// **'Puedo esperar hasta:'**
  String get waitlistWaitFor;

  /// No description provided for @waitlistHoldFor.
  ///
  /// In es, this message translates to:
  /// **'Reservar el cupo por:'**
  String get waitlistHoldFor;

  /// No description provided for @waitlistHoldHours.
  ///
  /// In es, this message translates to:
  /// **'{hours, plural, =1{1 hora} other{{hours} horas}}'**
  String waitlistHoldHours(int hours);

  /// No description provided for @waitlistJoined.
  ///
  /// In es, this message translates to:
  /// **'Estás en la lista de espera'**
  String get waitlistJoined;

  /// No description provided for @waitlistPosition.
  ///
  /// In es, this message translates to:
  /// **'Tu turno: {position}'**
  String waitlistPosition(int position);

  /// No description provided for @waitlistCode.
  ///
  /// In es, this message translates to:
  /// **'Código {code}'**
  String waitlistCode(int code);

  /// No description provided for @waitlistKeepCode.
  ///
  /// In es, this message translates to:
  /// **'Guarda este código: lo necesitas para reclamar o salir de la lista.'**
  String get waitlistKeepCode;

  /// No description provided for @waitlistNotifyWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'Te avisaremos por WhatsApp.'**
  String get waitlistNotifyWhatsapp;

  /// No description provided for @waitlistNotifyScreen.
  ///
  /// In es, this message translates to:
  /// **'Mantén esta página abierta o llámanos: te avisaremos aquí.'**
  String get waitlistNotifyScreen;

  /// No description provided for @waitlistOfferTitle.
  ///
  /// In es, this message translates to:
  /// **'¡Se liberó un cupo!'**
  String get waitlistOfferTitle;

  /// No description provided for @waitlistOfferBody.
  ///
  /// In es, this message translates to:
  /// **'Resérvalo antes de las {time}.'**
  String waitlistOfferBody(String time);

  /// No description provided for @waitlistClaim.
  ///
  /// In es, this message translates to:
  /// **'Reclamar mi cupo'**
  String get waitlistClaim;

  /// No description provided for @waitlistLeave.
  ///
  /// In es, this message translates to:
  /// **'Salir de la lista'**
  String get waitlistLeave;

  /// No description provided for @waitlistLeft.
  ///
  /// In es, this message translates to:
  /// **'Saliste de la lista de espera'**
  String get waitlistLeft;

  /// No description provided for @waitlistExpiredTitle.
  ///
  /// In es, this message translates to:
  /// **'Tu oferta venció'**
  String get waitlistExpiredTitle;

  /// No description provided for @waitlistExpiredHint.
  ///
  /// In es, this message translates to:
  /// **'Puedes volver a unirte a la lista.'**
  String get waitlistExpiredHint;

  /// No description provided for @waitlistWaitingCount.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{1 persona esperando} other{{count} personas esperando}}'**
  String waitlistWaitingCount(int count);

  /// No description provided for @waitlistLookupLabel.
  ///
  /// In es, this message translates to:
  /// **'Código de lista de espera'**
  String get waitlistLookupLabel;

  /// No description provided for @waitlistDeskTitle.
  ///
  /// In es, this message translates to:
  /// **'Lista de espera'**
  String get waitlistDeskTitle;

  /// No description provided for @waitlistDeskEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Nadie en lista de espera'**
  String get waitlistDeskEmptyTitle;

  /// No description provided for @waitlistDeskEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Cuando el parqueadero se llene, los clientes web podrán anotarse aquí.'**
  String get waitlistDeskEmptyHint;

  /// No description provided for @waitlistDeskOffered.
  ///
  /// In es, this message translates to:
  /// **'Oferta hasta {time}'**
  String waitlistDeskOffered(String time);

  /// No description provided for @waitlistDeskCallCustomer.
  ///
  /// In es, this message translates to:
  /// **'Llamar: el cliente no tiene WhatsApp automático'**
  String get waitlistDeskCallCustomer;

  /// No description provided for @waitlistDeskClaim.
  ///
  /// In es, this message translates to:
  /// **'Dar el cupo'**
  String get waitlistDeskClaim;

  /// No description provided for @waitlistDeskRemove.
  ///
  /// In es, this message translates to:
  /// **'Quitar de la lista'**
  String get waitlistDeskRemove;

  /// No description provided for @waitlistDeskRemoveBody.
  ///
  /// In es, this message translates to:
  /// **'Se quitará a {plate} de la lista y se liberará su oferta.'**
  String waitlistDeskRemoveBody(String plate);

  /// No description provided for @waitlistSettingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Lista de espera'**
  String get waitlistSettingsTitle;

  /// No description provided for @waitlistSettingsEnabled.
  ///
  /// In es, this message translates to:
  /// **'Activar lista de espera pública'**
  String get waitlistSettingsEnabled;

  /// No description provided for @waitlistSettingsClaimMinutes.
  ///
  /// In es, this message translates to:
  /// **'Minutos para reclamar una oferta'**
  String get waitlistSettingsClaimMinutes;

  /// No description provided for @waitlistSettingsMaxEntries.
  ///
  /// In es, this message translates to:
  /// **'Máximo de personas en lista'**
  String get waitlistSettingsMaxEntries;

  /// No description provided for @waitlistOfferChip.
  ///
  /// In es, this message translates to:
  /// **'Oferta'**
  String get waitlistOfferChip;

  /// No description provided for @notifTypeWaitlist.
  ///
  /// In es, this message translates to:
  /// **'Lista de espera'**
  String get notifTypeWaitlist;

  /// No description provided for @errorWaitlistDisabled.
  ///
  /// In es, this message translates to:
  /// **'La lista de espera no está disponible.'**
  String get errorWaitlistDisabled;

  /// No description provided for @errorWaitlistNotNeeded.
  ///
  /// In es, this message translates to:
  /// **'Hay cupo disponible: puedes reservar ahora.'**
  String get errorWaitlistNotNeeded;

  /// No description provided for @errorWaitlistExists.
  ///
  /// In es, this message translates to:
  /// **'Esa placa ya está en la lista de espera.'**
  String get errorWaitlistExists;

  /// No description provided for @errorWaitlistLimit.
  ///
  /// In es, this message translates to:
  /// **'Este celular ya tiene dos turnos en la lista.'**
  String get errorWaitlistLimit;

  /// No description provided for @errorWaitlistFull.
  ///
  /// In es, this message translates to:
  /// **'La lista de espera está llena.'**
  String get errorWaitlistFull;

  /// No description provided for @errorWaitlistWindow.
  ///
  /// In es, this message translates to:
  /// **'Elige un tiempo de espera válido.'**
  String get errorWaitlistWindow;

  /// No description provided for @errorWaitlistNotFound.
  ///
  /// In es, this message translates to:
  /// **'No encontramos ese turno.'**
  String get errorWaitlistNotFound;

  /// No description provided for @errorWaitlistNotOffered.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay un cupo para ti.'**
  String get errorWaitlistNotOffered;

  /// No description provided for @errorOfferGone.
  ///
  /// In es, this message translates to:
  /// **'La oferta ya no está disponible.'**
  String get errorOfferGone;

  /// No description provided for @reportWaitlistTitle.
  ///
  /// In es, this message translates to:
  /// **'Lista de espera'**
  String get reportWaitlistTitle;

  /// No description provided for @reportWaitlistJoined.
  ///
  /// In es, this message translates to:
  /// **'Anotados'**
  String get reportWaitlistJoined;

  /// No description provided for @reportWaitlistOffered.
  ///
  /// In es, this message translates to:
  /// **'Ofertas'**
  String get reportWaitlistOffered;

  /// No description provided for @reportWaitlistClaimed.
  ///
  /// In es, this message translates to:
  /// **'Reclamadas'**
  String get reportWaitlistClaimed;

  /// No description provided for @homeForecastTitle.
  ///
  /// In es, this message translates to:
  /// **'Pronóstico de ocupación'**
  String get homeForecastTitle;

  /// No description provided for @homeForecastHint.
  ///
  /// In es, this message translates to:
  /// **'Próximas 12 horas según el historial'**
  String get homeForecastHint;

  /// No description provided for @homeForecastFullAt.
  ///
  /// In es, this message translates to:
  /// **'{group}: se llenaría cerca de las {time}'**
  String homeForecastFullAt(String group, String time);

  /// No description provided for @homeForecastFullNow.
  ///
  /// In es, this message translates to:
  /// **'{group}: ya está lleno'**
  String homeForecastFullNow(String group);

  /// No description provided for @homeForecastNotFull.
  ///
  /// In es, this message translates to:
  /// **'No se prevé que se llene en las próximas 12 horas'**
  String get homeForecastNotFull;

  /// No description provided for @homeForecastGroupCar.
  ///
  /// In es, this message translates to:
  /// **'Autos'**
  String get homeForecastGroupCar;

  /// No description provided for @homeForecastGroupMoto.
  ///
  /// In es, this message translates to:
  /// **'Motos'**
  String get homeForecastGroupMoto;

  /// No description provided for @homeForecastConfidenceHigh.
  ///
  /// In es, this message translates to:
  /// **'Confianza alta'**
  String get homeForecastConfidenceHigh;

  /// No description provided for @homeForecastConfidenceMedium.
  ///
  /// In es, this message translates to:
  /// **'Confianza media'**
  String get homeForecastConfidenceMedium;

  /// No description provided for @homeForecastConfidenceLow.
  ///
  /// In es, this message translates to:
  /// **'Confianza baja'**
  String get homeForecastConfidenceLow;

  /// No description provided for @homeForecastBarSemantics.
  ///
  /// In es, this message translates to:
  /// **'{hour}:00, se esperan {expected} de {capacity}'**
  String homeForecastBarSemantics(int hour, int expected, int capacity);

  /// No description provided for @homeForecastInsufficient.
  ///
  /// In es, this message translates to:
  /// **'Aún reunimos historial para pronosticar'**
  String get homeForecastInsufficient;

  /// No description provided for @homeForecastNoCapacity.
  ///
  /// In es, this message translates to:
  /// **'Configura la capacidad para ver el pronóstico'**
  String get homeForecastNoCapacity;

  /// No description provided for @homeForecastDisabled.
  ///
  /// In es, this message translates to:
  /// **'El pronóstico está desactivado'**
  String get homeForecastDisabled;

  /// No description provided for @homeForecastUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Pronóstico no disponible'**
  String get homeForecastUnavailable;

  /// No description provided for @reportsForecastTitle.
  ///
  /// In es, this message translates to:
  /// **'Precisión del pronóstico'**
  String get reportsForecastTitle;

  /// No description provided for @reportsForecastSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Error medio al repetir el pronóstico sobre las últimas semanas'**
  String get reportsForecastSubtitle;

  /// No description provided for @reportsForecastRun.
  ///
  /// In es, this message translates to:
  /// **'Calcular precisión'**
  String get reportsForecastRun;

  /// No description provided for @reportsForecastMae.
  ///
  /// In es, this message translates to:
  /// **'Error medio: {value} vehículos'**
  String reportsForecastMae(String value);

  /// No description provided for @reportsForecastPriorOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo con el historial: {value}'**
  String reportsForecastPriorOnly(String value);

  /// No description provided for @reportsForecastBetter.
  ///
  /// In es, this message translates to:
  /// **'{percent} % mejor con datos en vivo'**
  String reportsForecastBetter(int percent);

  /// No description provided for @reportsForecastLead.
  ///
  /// In es, this message translates to:
  /// **'A {hours} h: {value}'**
  String reportsForecastLead(int hours, String value);

  /// No description provided for @reportsForecastEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay historial suficiente'**
  String get reportsForecastEmpty;

  /// No description provided for @reportsForecastUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo calcular la precisión'**
  String get reportsForecastUnavailable;

  /// No description provided for @publicForecastTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cuándo se llena?'**
  String get publicForecastTitle;

  /// No description provided for @publicForecastFullAt.
  ///
  /// In es, this message translates to:
  /// **'Suele llenarse cerca de las {time}'**
  String publicForecastFullAt(String time);

  /// No description provided for @publicForecastFullNow.
  ///
  /// In es, this message translates to:
  /// **'Ahora está lleno'**
  String get publicForecastFullNow;

  /// No description provided for @publicForecastNotFull.
  ///
  /// In es, this message translates to:
  /// **'No suele llenarse en las próximas horas'**
  String get publicForecastNotFull;

  /// No description provided for @publicForecastGroupCar.
  ///
  /// In es, this message translates to:
  /// **'Autos'**
  String get publicForecastGroupCar;

  /// No description provided for @publicForecastGroupMoto.
  ///
  /// In es, this message translates to:
  /// **'Motos'**
  String get publicForecastGroupMoto;

  /// No description provided for @publicForecastLevelFree.
  ///
  /// In es, this message translates to:
  /// **'Con espacio'**
  String get publicForecastLevelFree;

  /// No description provided for @publicForecastLevelBusy.
  ///
  /// In es, this message translates to:
  /// **'Concurrido'**
  String get publicForecastLevelBusy;

  /// No description provided for @publicForecastLevelFull.
  ///
  /// In es, this message translates to:
  /// **'Lleno'**
  String get publicForecastLevelFull;

  /// No description provided for @publicForecastDisclaimer.
  ///
  /// In es, this message translates to:
  /// **'Estimación según días anteriores; puede variar.'**
  String get publicForecastDisclaimer;

  /// No description provided for @navAnomalies.
  ///
  /// In es, this message translates to:
  /// **'Anomalías'**
  String get navAnomalies;

  /// No description provided for @anomaliesTitle.
  ///
  /// In es, this message translates to:
  /// **'Anomalías de caja'**
  String get anomaliesTitle;

  /// No description provided for @anomaliesSettings.
  ///
  /// In es, this message translates to:
  /// **'Umbrales'**
  String get anomaliesSettings;

  /// No description provided for @anomaliesOpenCount.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{1 abierta} other{{count} abiertas}}'**
  String anomaliesOpenCount(int count);

  /// No description provided for @anomaliesStatusOpen.
  ///
  /// In es, this message translates to:
  /// **'Abiertas'**
  String get anomaliesStatusOpen;

  /// No description provided for @anomaliesStatusAcknowledged.
  ///
  /// In es, this message translates to:
  /// **'Reconocidas'**
  String get anomaliesStatusAcknowledged;

  /// No description provided for @anomaliesStatusDismissed.
  ///
  /// In es, this message translates to:
  /// **'Descartadas'**
  String get anomaliesStatusDismissed;

  /// No description provided for @anomaliesStatusAll.
  ///
  /// In es, this message translates to:
  /// **'Todas'**
  String get anomaliesStatusAll;

  /// No description provided for @anomaliesClearFilters.
  ///
  /// In es, this message translates to:
  /// **'Limpiar filtros'**
  String get anomaliesClearFilters;

  /// No description provided for @anomaliesRuleLabel.
  ///
  /// In es, this message translates to:
  /// **'Regla'**
  String get anomaliesRuleLabel;

  /// No description provided for @anomaliesSeverityLabel.
  ///
  /// In es, this message translates to:
  /// **'Severidad'**
  String get anomaliesSeverityLabel;

  /// No description provided for @anomaliesSeverityLow.
  ///
  /// In es, this message translates to:
  /// **'Baja'**
  String get anomaliesSeverityLow;

  /// No description provided for @anomaliesSeverityMedium.
  ///
  /// In es, this message translates to:
  /// **'Media'**
  String get anomaliesSeverityMedium;

  /// No description provided for @anomaliesSeverityHigh.
  ///
  /// In es, this message translates to:
  /// **'Alta'**
  String get anomaliesSeverityHigh;

  /// No description provided for @anomalyRuleShiftShortage.
  ///
  /// In es, this message translates to:
  /// **'Faltantes repetidos'**
  String get anomalyRuleShiftShortage;

  /// No description provided for @anomalyRuleLostTicketRate.
  ///
  /// In es, this message translates to:
  /// **'Tasa alta de ticket perdido'**
  String get anomalyRuleLostTicketRate;

  /// No description provided for @anomalyRulePostCloseAdjustment.
  ///
  /// In es, this message translates to:
  /// **'Ajuste después del cierre'**
  String get anomalyRulePostCloseAdjustment;

  /// No description provided for @anomalyRuleZeroCharge.
  ///
  /// In es, this message translates to:
  /// **'Salida sin cobro'**
  String get anomalyRuleZeroCharge;

  /// No description provided for @anomalyRuleShortLostTicket.
  ///
  /// In es, this message translates to:
  /// **'Ticket perdido con estadía corta'**
  String get anomalyRuleShortLostTicket;

  /// No description provided for @anomalyRuleDiscountRate.
  ///
  /// In es, this message translates to:
  /// **'Descuentos frecuentes'**
  String get anomalyRuleDiscountRate;

  /// No description provided for @anomalyRuleShiftOpenLong.
  ///
  /// In es, this message translates to:
  /// **'Turno abierto demasiado tiempo'**
  String get anomalyRuleShiftOpenLong;

  /// No description provided for @anomalyRuleSessionOpenLong.
  ///
  /// In es, this message translates to:
  /// **'Vehículo dentro por muchos días'**
  String get anomalyRuleSessionOpenLong;

  /// No description provided for @anomalyDescShiftShortage.
  ///
  /// In es, this message translates to:
  /// **'{count} turnos con faltante, total {amount}'**
  String anomalyDescShiftShortage(int count, String amount);

  /// No description provided for @anomalyDescLostTicketRate.
  ///
  /// In es, this message translates to:
  /// **'{rate} % de tickets perdidos frente a {baseline} % de la sede'**
  String anomalyDescLostTicketRate(String rate, String baseline);

  /// No description provided for @anomalyDescPostCloseAdjustment.
  ///
  /// In es, this message translates to:
  /// **'Diferencia {from} → {to} ajustada por {admin}'**
  String anomalyDescPostCloseAdjustment(String from, String to, String admin);

  /// No description provided for @anomalyDescZeroCharge.
  ///
  /// In es, this message translates to:
  /// **'{plate} salió sin cobro ({method})'**
  String anomalyDescZeroCharge(String plate, String method);

  /// No description provided for @anomalyDescShortLostTicket.
  ///
  /// In es, this message translates to:
  /// **'{plate}: ticket perdido tras {minutes} min'**
  String anomalyDescShortLostTicket(String plate, int minutes);

  /// No description provided for @anomalyDescDiscountRate.
  ///
  /// In es, this message translates to:
  /// **'{count} descuentos ({share} % de las salidas)'**
  String anomalyDescDiscountRate(int count, String share);

  /// No description provided for @anomalyDescShiftOpenLong.
  ///
  /// In es, this message translates to:
  /// **'Abierto desde hace {hours} h'**
  String anomalyDescShiftOpenLong(int hours);

  /// No description provided for @anomalyDescSessionOpenLong.
  ///
  /// In es, this message translates to:
  /// **'{plate} lleva {days} días dentro'**
  String anomalyDescSessionOpenLong(String plate, int days);

  /// No description provided for @anomalyAcknowledge.
  ///
  /// In es, this message translates to:
  /// **'Reconocer'**
  String get anomalyAcknowledge;

  /// No description provided for @anomalyDismiss.
  ///
  /// In es, this message translates to:
  /// **'Descartar'**
  String get anomalyDismiss;

  /// No description provided for @anomalyNoteLabel.
  ///
  /// In es, this message translates to:
  /// **'Nota'**
  String get anomalyNoteLabel;

  /// No description provided for @anomalyNoteRequired.
  ///
  /// In es, this message translates to:
  /// **'Escribe una nota de al menos 3 caracteres'**
  String get anomalyNoteRequired;

  /// No description provided for @anomalyViewAudit.
  ///
  /// In es, this message translates to:
  /// **'Ver auditoría'**
  String get anomalyViewAudit;

  /// No description provided for @anomalyViewContext.
  ///
  /// In es, this message translates to:
  /// **'Ver detalle'**
  String get anomalyViewContext;

  /// No description provided for @anomaliesEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Todo en orden'**
  String get anomaliesEmptyTitle;

  /// No description provided for @anomaliesEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay anomalías con estos filtros.'**
  String get anomaliesEmpty;

  /// No description provided for @anomaliesSettingsEnabled.
  ///
  /// In es, this message translates to:
  /// **'Detección activa'**
  String get anomaliesSettingsEnabled;

  /// No description provided for @anomaliesSettingsSaved.
  ///
  /// In es, this message translates to:
  /// **'Umbrales guardados'**
  String get anomaliesSettingsSaved;

  /// No description provided for @anomaliesSettingsWindowDays.
  ///
  /// In es, this message translates to:
  /// **'Ventana (días)'**
  String get anomaliesSettingsWindowDays;

  /// No description provided for @anomaliesSettingsShortageMinAmount.
  ///
  /// In es, this message translates to:
  /// **'Faltante mínimo por turno'**
  String get anomaliesSettingsShortageMinAmount;

  /// No description provided for @anomaliesSettingsShortageMinShifts.
  ///
  /// In es, this message translates to:
  /// **'Turnos con faltante para alertar'**
  String get anomaliesSettingsShortageMinShifts;

  /// No description provided for @anomaliesSettingsLostTicketMinClosed.
  ///
  /// In es, this message translates to:
  /// **'Salidas mínimas por operador'**
  String get anomaliesSettingsLostTicketMinClosed;

  /// No description provided for @anomaliesSettingsLostTicketMinRatePct.
  ///
  /// In es, this message translates to:
  /// **'Tasa mínima de ticket perdido (%)'**
  String get anomaliesSettingsLostTicketMinRatePct;

  /// No description provided for @anomaliesSettingsLostTicketFactorPct.
  ///
  /// In es, this message translates to:
  /// **'Veces la tasa de la sede (%)'**
  String get anomaliesSettingsLostTicketFactorPct;

  /// No description provided for @anomaliesSettingsAdjustmentMinAmount.
  ///
  /// In es, this message translates to:
  /// **'Ajuste mínimo tras el cierre'**
  String get anomaliesSettingsAdjustmentMinAmount;

  /// No description provided for @anomaliesSettingsShortStayMinutes.
  ///
  /// In es, this message translates to:
  /// **'Estadía corta (minutos)'**
  String get anomaliesSettingsShortStayMinutes;

  /// No description provided for @anomaliesSettingsDiscountMinCount.
  ///
  /// In es, this message translates to:
  /// **'Descuentos mínimos por admin'**
  String get anomaliesSettingsDiscountMinCount;

  /// No description provided for @anomaliesSettingsDiscountSharePct.
  ///
  /// In es, this message translates to:
  /// **'Cuota de descuentos (%)'**
  String get anomaliesSettingsDiscountSharePct;

  /// No description provided for @anomaliesSettingsShiftOpenHours.
  ///
  /// In es, this message translates to:
  /// **'Horas para turno abierto'**
  String get anomaliesSettingsShiftOpenHours;

  /// No description provided for @anomaliesSettingsSessionOpenDays.
  ///
  /// In es, this message translates to:
  /// **'Días para vehículo dentro'**
  String get anomaliesSettingsSessionOpenDays;

  /// No description provided for @notifTypeCashAnomaly.
  ///
  /// In es, this message translates to:
  /// **'Anomalía de caja'**
  String get notifTypeCashAnomaly;

  /// No description provided for @errorAnomalyNotFound.
  ///
  /// In es, this message translates to:
  /// **'No encontramos esa anomalía'**
  String get errorAnomalyNotFound;

  /// No description provided for @errorAnomalyAlreadyResolved.
  ///
  /// In es, this message translates to:
  /// **'Esa anomalía ya fue revisada'**
  String get errorAnomalyAlreadyResolved;

  /// No description provided for @errorAnomalyNoteRequired.
  ///
  /// In es, this message translates to:
  /// **'Escribe una nota de al menos 3 caracteres'**
  String get errorAnomalyNoteRequired;

  /// No description provided for @errorInvalidAnomalySetting.
  ///
  /// In es, this message translates to:
  /// **'Revisa los valores de los umbrales'**
  String get errorInvalidAnomalySetting;

  /// No description provided for @syncQueued.
  ///
  /// In es, this message translates to:
  /// **'{count} en cola, se reintentarán solos.'**
  String syncQueued(int count);

  /// No description provided for @syncRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar cambio'**
  String get syncRetry;

  /// No description provided for @syncLegacyOwnerUnknown.
  ///
  /// In es, this message translates to:
  /// **'Este cambio se encoló antes de registrar a su autor. Revísalo y reinténtalo o descártalo.'**
  String get syncLegacyOwnerUnknown;

  /// No description provided for @syncDeleteUnconfirmed.
  ///
  /// In es, this message translates to:
  /// **'No se encontró el registro en el parqueadero actual. Si lo eliminaste en otro parqueadero, cámbiate a ese y reintenta. Si ya no existe, descarta este cambio.'**
  String get syncDeleteUnconfirmed;

  /// No description provided for @syncLotUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Ya no tienes acceso al parqueadero donde se hizo este cambio. Pide acceso y reintenta, o descártalo.'**
  String get syncLotUnavailable;

  /// No description provided for @syncDiscard.
  ///
  /// In es, this message translates to:
  /// **'Descartar cambio'**
  String get syncDiscard;

  /// No description provided for @syncUnknownError.
  ///
  /// In es, this message translates to:
  /// **'Error desconocido'**
  String get syncUnknownError;

  /// No description provided for @entityVehicle.
  ///
  /// In es, this message translates to:
  /// **'Vehículo'**
  String get entityVehicle;

  /// No description provided for @entityTariff.
  ///
  /// In es, this message translates to:
  /// **'Tarifa'**
  String get entityTariff;

  /// No description provided for @entityCategory.
  ///
  /// In es, this message translates to:
  /// **'Categoría'**
  String get entityCategory;

  /// No description provided for @entityCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get entityCheckIn;

  /// No description provided for @entityCheckOut.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get entityCheckOut;

  /// No description provided for @entitySettings.
  ///
  /// In es, this message translates to:
  /// **'Configuración'**
  String get entitySettings;

  /// No description provided for @categoryFullHint.
  ///
  /// In es, this message translates to:
  /// **'Las categorías llenas aparecen deshabilitadas.'**
  String get categoryFullHint;

  /// No description provided for @navLots.
  ///
  /// In es, this message translates to:
  /// **'Sedes'**
  String get navLots;

  /// No description provided for @lotMembersTitle.
  ///
  /// In es, this message translates to:
  /// **'Miembros de {name}'**
  String lotMembersTitle(String name);

  /// No description provided for @lotMembersEmpty.
  ///
  /// In es, this message translates to:
  /// **'Esta sede no tiene usuarios'**
  String get lotMembersEmpty;

  /// No description provided for @userInactive.
  ///
  /// In es, this message translates to:
  /// **'inactivo'**
  String get userInactive;

  /// No description provided for @lotsTitle.
  ///
  /// In es, this message translates to:
  /// **'Sedes del parqueadero'**
  String get lotsTitle;

  /// No description provided for @navAudit.
  ///
  /// In es, this message translates to:
  /// **'Auditoría'**
  String get navAudit;

  /// No description provided for @navDiagnostics.
  ///
  /// In es, this message translates to:
  /// **'Diagnóstico'**
  String get navDiagnostics;

  /// No description provided for @diagnosticsTitle.
  ///
  /// In es, this message translates to:
  /// **'Diagnóstico'**
  String get diagnosticsTitle;

  /// No description provided for @diagnosticsWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp'**
  String get diagnosticsWhatsapp;

  /// No description provided for @diagnosticsWhatsappPending.
  ///
  /// In es, this message translates to:
  /// **'En cola'**
  String get diagnosticsWhatsappPending;

  /// No description provided for @diagnosticsWhatsappFailedCount.
  ///
  /// In es, this message translates to:
  /// **'Fallidos'**
  String get diagnosticsWhatsappFailedCount;

  /// No description provided for @diagnosticsWhatsappSent.
  ///
  /// In es, this message translates to:
  /// **'Enviados (24 h)'**
  String get diagnosticsWhatsappSent;

  /// No description provided for @diagnosticsWhatsappEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin mensajes de WhatsApp en el periodo'**
  String get diagnosticsWhatsappEmpty;

  /// No description provided for @diagnosticsWhatsappAttempts.
  ///
  /// In es, this message translates to:
  /// **'{count} intentos'**
  String diagnosticsWhatsappAttempts(int count);

  /// No description provided for @diagnosticsSystem.
  ///
  /// In es, this message translates to:
  /// **'Sistema'**
  String get diagnosticsSystem;

  /// No description provided for @diagnosticsMigrations.
  ///
  /// In es, this message translates to:
  /// **'Migraciones aplicadas ({count})'**
  String diagnosticsMigrations(int count);

  /// No description provided for @diagnosticsLots.
  ///
  /// In es, this message translates to:
  /// **'Sedes activas: {active} de {total}'**
  String diagnosticsLots(int active, int total);

  /// No description provided for @diagnosticsOpenSessions.
  ///
  /// In es, this message translates to:
  /// **'Sesiones abiertas'**
  String get diagnosticsOpenSessions;

  /// No description provided for @diagnosticsStaleSessions.
  ///
  /// In es, this message translates to:
  /// **'Sesiones abiertas +24 h'**
  String get diagnosticsStaleSessions;

  /// No description provided for @diagnosticsOpenShifts.
  ///
  /// In es, this message translates to:
  /// **'Turnos abiertos +12 h'**
  String get diagnosticsOpenShifts;

  /// No description provided for @diagnosticsPendingPayments.
  ///
  /// In es, this message translates to:
  /// **'Pagos de mensualidad pendientes'**
  String get diagnosticsPendingPayments;

  /// No description provided for @diagnosticsReservations.
  ///
  /// In es, this message translates to:
  /// **'Reservas activas'**
  String get diagnosticsReservations;

  /// No description provided for @diagnosticsIdempotency.
  ///
  /// In es, this message translates to:
  /// **'Claves de idempotencia'**
  String get diagnosticsIdempotency;

  /// No description provided for @diagnosticsNotifications.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones'**
  String get diagnosticsNotifications;

  /// No description provided for @diagnosticsPendingPush.
  ///
  /// In es, this message translates to:
  /// **'Pendientes de push'**
  String get diagnosticsPendingPush;

  /// No description provided for @diagnosticsDeadPush.
  ///
  /// In es, this message translates to:
  /// **'Fallidas tras 3 intentos'**
  String get diagnosticsDeadPush;

  /// No description provided for @diagnosticsUnread.
  ///
  /// In es, this message translates to:
  /// **'Sin leer / total'**
  String get diagnosticsUnread;

  /// No description provided for @diagnosticsStorage.
  ///
  /// In es, this message translates to:
  /// **'Almacenamiento'**
  String get diagnosticsStorage;

  /// No description provided for @diagnosticsErrors.
  ///
  /// In es, this message translates to:
  /// **'Errores de la app ({count})'**
  String diagnosticsErrors(int count);

  /// No description provided for @diagnosticsErrorsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin errores reportados en los últimos 7 días'**
  String get diagnosticsErrorsEmpty;

  /// No description provided for @diagnosticsErrorDetail.
  ///
  /// In es, this message translates to:
  /// **'Detalle del error'**
  String get diagnosticsErrorDetail;

  /// No description provided for @auditExport.
  ///
  /// In es, this message translates to:
  /// **'Exportar'**
  String get auditExport;

  /// No description provided for @auditExportPdf.
  ///
  /// In es, this message translates to:
  /// **'Exportar PDF'**
  String get auditExportPdf;

  /// No description provided for @auditExportCsv.
  ///
  /// In es, this message translates to:
  /// **'Copiar CSV'**
  String get auditExportCsv;

  /// No description provided for @auditCopied.
  ///
  /// In es, this message translates to:
  /// **'CSV copiado al portapapeles'**
  String get auditCopied;

  /// No description provided for @auditActor.
  ///
  /// In es, this message translates to:
  /// **'Actor'**
  String get auditActor;

  /// No description provided for @auditAllActors.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get auditAllActors;

  /// No description provided for @auditSearch.
  ///
  /// In es, this message translates to:
  /// **'Buscar'**
  String get auditSearch;

  /// No description provided for @auditSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Placa, usuario, tabla o valor'**
  String get auditSearchHint;

  /// No description provided for @auditTitle.
  ///
  /// In es, this message translates to:
  /// **'Auditoría'**
  String get auditTitle;

  /// No description provided for @auditTable.
  ///
  /// In es, this message translates to:
  /// **'Tabla'**
  String get auditTable;

  /// No description provided for @auditAllTables.
  ///
  /// In es, this message translates to:
  /// **'Todas'**
  String get auditAllTables;

  /// No description provided for @auditFilterDates.
  ///
  /// In es, this message translates to:
  /// **'Filtrar por fecha'**
  String get auditFilterDates;

  /// No description provided for @auditEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin cambios registrados'**
  String get auditEmpty;

  /// No description provided for @auditChangesTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambios'**
  String get auditChangesTitle;

  /// No description provided for @lotAdd.
  ///
  /// In es, this message translates to:
  /// **'Nueva sede'**
  String get lotAdd;

  /// No description provided for @lotCode.
  ///
  /// In es, this message translates to:
  /// **'Código (2-10 letras/números)'**
  String get lotCode;

  /// No description provided for @lotLabel.
  ///
  /// In es, this message translates to:
  /// **'Sede'**
  String get lotLabel;

  /// No description provided for @lotName.
  ///
  /// In es, this message translates to:
  /// **'Nombre de la sede'**
  String get lotName;

  /// No description provided for @lotAddress.
  ///
  /// In es, this message translates to:
  /// **'Dirección (opcional)'**
  String get lotAddress;

  /// No description provided for @lotsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay sedes'**
  String get lotsEmpty;

  /// No description provided for @lotMembers.
  ///
  /// In es, this message translates to:
  /// **'{count} usuarios'**
  String lotMembers(int count);

  /// No description provided for @navReservations.
  ///
  /// In es, this message translates to:
  /// **'Reservas'**
  String get navReservations;

  /// No description provided for @reservationsTitle.
  ///
  /// In es, this message translates to:
  /// **'Reservas de cupo'**
  String get reservationsTitle;

  /// No description provided for @reservationAdd.
  ///
  /// In es, this message translates to:
  /// **'Nueva reserva'**
  String get reservationAdd;

  /// No description provided for @reservationCreated.
  ///
  /// In es, this message translates to:
  /// **'Reserva creada'**
  String get reservationCreated;

  /// No description provided for @reservationCancelled.
  ///
  /// In es, this message translates to:
  /// **'Reserva cancelada'**
  String get reservationCancelled;

  /// No description provided for @reservationsEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay reservas activas'**
  String get reservationsEmpty;

  /// No description provided for @reservationExpiresIn.
  ///
  /// In es, this message translates to:
  /// **'Vence en {duration}'**
  String reservationExpiresIn(String duration);

  /// No description provided for @reservationInGrace.
  ///
  /// In es, this message translates to:
  /// **'En tolerancia'**
  String get reservationInGrace;

  /// No description provided for @reservationQuick2h.
  ///
  /// In es, this message translates to:
  /// **'+2 h'**
  String get reservationQuick2h;

  /// No description provided for @reservationQuick4h.
  ///
  /// In es, this message translates to:
  /// **'+4 h'**
  String get reservationQuick4h;

  /// No description provided for @reservationEndOfDay.
  ///
  /// In es, this message translates to:
  /// **'Fin del día'**
  String get reservationEndOfDay;

  /// No description provided for @reservationUntil.
  ///
  /// In es, this message translates to:
  /// **'Hasta {when}'**
  String reservationUntil(String when);

  /// No description provided for @reservationUntilLabel.
  ///
  /// In es, this message translates to:
  /// **'Reservar hasta {when}'**
  String reservationUntilLabel(String when);

  /// No description provided for @reservationNotes.
  ///
  /// In es, this message translates to:
  /// **'Notas (opcional)'**
  String get reservationNotes;

  /// No description provided for @reservationCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Registrar entrada'**
  String get reservationCheckIn;

  /// No description provided for @checkInHoldTitle.
  ///
  /// In es, this message translates to:
  /// **'Reserva activa'**
  String get checkInHoldTitle;

  /// No description provided for @reservationCancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar reserva'**
  String get reservationCancel;

  /// No description provided for @reservationCancelTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cancelar la reserva?'**
  String get reservationCancelTitle;

  /// No description provided for @reservationCancelBody.
  ///
  /// In es, this message translates to:
  /// **'Se liberará el cupo reservado para {plate}.'**
  String reservationCancelBody(String plate);

  /// No description provided for @sidebarCollapse.
  ///
  /// In es, this message translates to:
  /// **'Contraer menú'**
  String get sidebarCollapse;

  /// No description provided for @sidebarExpand.
  ///
  /// In es, this message translates to:
  /// **'Expandir menú'**
  String get sidebarExpand;

  /// No description provided for @navGroupOperation.
  ///
  /// In es, this message translates to:
  /// **'Operación'**
  String get navGroupOperation;

  /// No description provided for @navGroupManagement.
  ///
  /// In es, this message translates to:
  /// **'Gestión'**
  String get navGroupManagement;

  /// No description provided for @navHome.
  ///
  /// In es, this message translates to:
  /// **'Inicio'**
  String get navHome;

  /// No description provided for @navCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get navCheckIn;

  /// No description provided for @navCheckOut.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get navCheckOut;

  /// No description provided for @navVehicles.
  ///
  /// In es, this message translates to:
  /// **'Vehículos'**
  String get navVehicles;

  /// No description provided for @navTariffs.
  ///
  /// In es, this message translates to:
  /// **'Tarifas'**
  String get navTariffs;

  /// No description provided for @navCategories.
  ///
  /// In es, this message translates to:
  /// **'Categorías'**
  String get navCategories;

  /// No description provided for @navMonthlyPasses.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades'**
  String get navMonthlyPasses;

  /// No description provided for @navUsers.
  ///
  /// In es, this message translates to:
  /// **'Usuarios'**
  String get navUsers;

  /// No description provided for @navReports.
  ///
  /// In es, this message translates to:
  /// **'Reportes'**
  String get navReports;

  /// No description provided for @navSettings.
  ///
  /// In es, this message translates to:
  /// **'Configuración'**
  String get navSettings;

  /// No description provided for @navContact.
  ///
  /// In es, this message translates to:
  /// **'Contacto'**
  String get navContact;

  /// No description provided for @navNotifications.
  ///
  /// In es, this message translates to:
  /// **'Avisos'**
  String get navNotifications;

  /// No description provided for @webPushTitle.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones del navegador'**
  String get webPushTitle;

  /// No description provided for @webPushSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Recibe avisos aunque la pestaña esté cerrada.'**
  String get webPushSubtitle;

  /// No description provided for @webPushDenied.
  ///
  /// In es, this message translates to:
  /// **'El navegador no dio permiso para las notificaciones'**
  String get webPushDenied;

  /// No description provided for @notificationsTitle.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones'**
  String get notificationsTitle;

  /// No description provided for @notificationsEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay notificaciones'**
  String get notificationsEmpty;

  /// No description provided for @notificationsMarkAll.
  ///
  /// In es, this message translates to:
  /// **'Marcar todo leído'**
  String get notificationsMarkAll;

  /// No description provided for @navRecords.
  ///
  /// In es, this message translates to:
  /// **'Registros'**
  String get navRecords;

  /// No description provided for @recordsTitle.
  ///
  /// In es, this message translates to:
  /// **'Registros de vehículos'**
  String get recordsTitle;

  /// No description provided for @recordsCount.
  ///
  /// In es, this message translates to:
  /// **'{count} registros'**
  String recordsCount(int count);

  /// No description provided for @recordsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin registros para «{plate}»'**
  String recordsEmpty(String plate);

  /// No description provided for @recordsEmptyAll.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay registros en esta sede'**
  String get recordsEmptyAll;

  /// No description provided for @recordsClearFilter.
  ///
  /// In es, this message translates to:
  /// **'Ver todos'**
  String get recordsClearFilter;

  /// No description provided for @recordsOpenSince.
  ///
  /// In es, this message translates to:
  /// **'Dentro desde {since} · {duration}'**
  String recordsOpenSince(String since, String duration);

  /// No description provided for @recordsWindow.
  ///
  /// In es, this message translates to:
  /// **'{entry} → {exit} · {duration}'**
  String recordsWindow(String duration, String entry, String exit);

  /// No description provided for @recordsRangeAll.
  ///
  /// In es, this message translates to:
  /// **'Todo'**
  String get recordsRangeAll;

  /// No description provided for @recordsRangeToday.
  ///
  /// In es, this message translates to:
  /// **'Hoy'**
  String get recordsRangeToday;

  /// No description provided for @recordsRangeWeek.
  ///
  /// In es, this message translates to:
  /// **'7 días'**
  String get recordsRangeWeek;

  /// No description provided for @recordsRangeMonth.
  ///
  /// In es, this message translates to:
  /// **'30 días'**
  String get recordsRangeMonth;

  /// No description provided for @recordsRangeTooltip.
  ///
  /// In es, this message translates to:
  /// **'Rango de fechas'**
  String get recordsRangeTooltip;

  /// No description provided for @recordsExportCsv.
  ///
  /// In es, this message translates to:
  /// **'Copiar CSV'**
  String get recordsExportCsv;

  /// No description provided for @recordsExportPdf.
  ///
  /// In es, this message translates to:
  /// **'Exportar PDF'**
  String get recordsExportPdf;

  /// No description provided for @recordsCsvCopied.
  ///
  /// In es, this message translates to:
  /// **'CSV copiado al portapapeles'**
  String get recordsCsvCopied;

  /// No description provided for @recordsExportEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay registros para exportar'**
  String get recordsExportEmpty;

  /// No description provided for @recordsExportPartial.
  ///
  /// In es, this message translates to:
  /// **'Se exportaron los {count} registros más recientes de {total}. Elige un rango de fechas más corto para exportarlos todos.'**
  String recordsExportPartial(int count, int total);

  /// No description provided for @recordsEntry.
  ///
  /// In es, this message translates to:
  /// **'Ingreso'**
  String get recordsEntry;

  /// No description provided for @recordsExit.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get recordsExit;

  /// No description provided for @recordsDuration.
  ///
  /// In es, this message translates to:
  /// **'Duración'**
  String get recordsDuration;

  /// No description provided for @recordsAmount.
  ///
  /// In es, this message translates to:
  /// **'Cobro'**
  String get recordsAmount;

  /// No description provided for @recordsLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más'**
  String get recordsLoadMore;

  /// No description provided for @navHistory.
  ///
  /// In es, this message translates to:
  /// **'Historial'**
  String get navHistory;

  /// No description provided for @homeShift.
  ///
  /// In es, this message translates to:
  /// **'Turno / Caja'**
  String get homeShift;

  /// No description provided for @checkOutNoShift.
  ///
  /// In es, this message translates to:
  /// **'No hay turno abierto: este cobro no entrará en el arqueo.'**
  String get checkOutNoShift;

  /// No description provided for @shiftUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Turno no disponible'**
  String get shiftUnavailable;

  /// No description provided for @shiftOffline.
  ///
  /// In es, this message translates to:
  /// **'Necesitas conexión para operar la caja y el arqueo.'**
  String get shiftOffline;

  /// No description provided for @shiftHistoryFilter.
  ///
  /// In es, this message translates to:
  /// **'Filtrar por fecha'**
  String get shiftHistoryFilter;

  /// No description provided for @shiftHistoryClearFilter.
  ///
  /// In es, this message translates to:
  /// **'Quitar filtro'**
  String get shiftHistoryClearFilter;

  /// No description provided for @shiftHistoryEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay turnos en el rango seleccionado'**
  String get shiftHistoryEmpty;

  /// No description provided for @shiftCardSales.
  ///
  /// In es, this message translates to:
  /// **'Ventas con tarjeta'**
  String get shiftCardSales;

  /// No description provided for @shiftTransferSales.
  ///
  /// In es, this message translates to:
  /// **'Ventas por transferencia'**
  String get shiftTransferSales;

  /// No description provided for @shiftPassSales.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades'**
  String get shiftPassSales;

  /// No description provided for @shiftSessionCount.
  ///
  /// In es, this message translates to:
  /// **'Salidas cobradas'**
  String get shiftSessionCount;

  /// No description provided for @shiftCashMovements.
  ///
  /// In es, this message translates to:
  /// **'Movimientos de caja'**
  String get shiftCashMovements;

  /// No description provided for @shiftReconciliation.
  ///
  /// In es, this message translates to:
  /// **'Arqueo'**
  String get shiftReconciliation;

  /// No description provided for @shiftNotesTitle.
  ///
  /// In es, this message translates to:
  /// **'Notas'**
  String get shiftNotesTitle;

  /// No description provided for @actionExportPdf.
  ///
  /// In es, this message translates to:
  /// **'Exportar PDF'**
  String get actionExportPdf;

  /// No description provided for @actionShare.
  ///
  /// In es, this message translates to:
  /// **'Compartir'**
  String get actionShare;

  /// No description provided for @shiftTitle.
  ///
  /// In es, this message translates to:
  /// **'Turno / Caja'**
  String get shiftTitle;

  /// No description provided for @shiftNoOpen.
  ///
  /// In es, this message translates to:
  /// **'No hay turno abierto'**
  String get shiftNoOpen;

  /// No description provided for @shiftOpeningFloat.
  ///
  /// In es, this message translates to:
  /// **'Base inicial'**
  String get shiftOpeningFloat;

  /// No description provided for @shiftOpen.
  ///
  /// In es, this message translates to:
  /// **'Abrir turno'**
  String get shiftOpen;

  /// No description provided for @shiftOpenTitle.
  ///
  /// In es, this message translates to:
  /// **'Turno abierto'**
  String get shiftOpenTitle;

  /// No description provided for @shiftOpenedDone.
  ///
  /// In es, this message translates to:
  /// **'Turno abierto correctamente'**
  String get shiftOpenedDone;

  /// No description provided for @shiftClosedDone.
  ///
  /// In es, this message translates to:
  /// **'Turno cerrado correctamente'**
  String get shiftClosedDone;

  /// No description provided for @shiftMovementDone.
  ///
  /// In es, this message translates to:
  /// **'Movimiento de caja registrado'**
  String get shiftMovementDone;

  /// No description provided for @shiftAdjustedDone.
  ///
  /// In es, this message translates to:
  /// **'Cierre del turno corregido'**
  String get shiftAdjustedDone;

  /// No description provided for @shiftOpenedAt.
  ///
  /// In es, this message translates to:
  /// **'Abierto: {time}'**
  String shiftOpenedAt(String time);

  /// No description provided for @shiftSales.
  ///
  /// In es, this message translates to:
  /// **'Ventas'**
  String get shiftSales;

  /// No description provided for @shiftCashSales.
  ///
  /// In es, this message translates to:
  /// **'Ventas en efectivo'**
  String get shiftCashSales;

  /// No description provided for @shiftWithdrawals.
  ///
  /// In es, this message translates to:
  /// **'Retiros'**
  String get shiftWithdrawals;

  /// No description provided for @shiftDeposits.
  ///
  /// In es, this message translates to:
  /// **'Ingresos de efectivo'**
  String get shiftDeposits;

  /// No description provided for @shiftDiscounts.
  ///
  /// In es, this message translates to:
  /// **'Descuentos'**
  String get shiftDiscounts;

  /// No description provided for @shiftPassPayments.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades cobradas'**
  String get shiftPassPayments;

  /// No description provided for @shiftPassCash.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades en efectivo'**
  String get shiftPassCash;

  /// No description provided for @shiftExpectedCash.
  ///
  /// In es, this message translates to:
  /// **'Efectivo esperado'**
  String get shiftExpectedCash;

  /// No description provided for @shiftSessions.
  ///
  /// In es, this message translates to:
  /// **'Salidas'**
  String get shiftSessions;

  /// No description provided for @shiftWithdraw.
  ///
  /// In es, this message translates to:
  /// **'Retirar efectivo'**
  String get shiftWithdraw;

  /// No description provided for @shiftDeposit.
  ///
  /// In es, this message translates to:
  /// **'Ingresar efectivo'**
  String get shiftDeposit;

  /// No description provided for @shiftClose.
  ///
  /// In es, this message translates to:
  /// **'Cerrar turno'**
  String get shiftClose;

  /// No description provided for @shiftPendingTitle.
  ///
  /// In es, this message translates to:
  /// **'Hay cobros sin enviar'**
  String get shiftPendingTitle;

  /// No description provided for @shiftPendingBody.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{Falta enviar 1 cobro} other{Faltan enviar {count} cobros}}. Si cierras ahora, ese dinero no quedará en este turno y el arqueo no cuadrará. Espera a que se envíen o ciérralo igualmente.'**
  String shiftPendingBody(int count);

  /// No description provided for @shiftDifferenceConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'El arqueo no cuadra'**
  String get shiftDifferenceConfirmTitle;

  /// No description provided for @shiftDifferenceConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'Diferencia de {amount} frente al efectivo esperado. ¿Cerrar el turno igualmente?'**
  String shiftDifferenceConfirmBody(String amount);

  /// No description provided for @shiftClosedTitle.
  ///
  /// In es, this message translates to:
  /// **'Turno cerrado'**
  String get shiftClosedTitle;

  /// No description provided for @cashCountTitle.
  ///
  /// In es, this message translates to:
  /// **'Contar efectivo'**
  String get cashCountTitle;

  /// No description provided for @cashCountUse.
  ///
  /// In es, this message translates to:
  /// **'Usar {amount}'**
  String cashCountUse(String amount);

  /// No description provided for @shiftAdjust.
  ///
  /// In es, this message translates to:
  /// **'Corregir cierre de turno'**
  String get shiftAdjust;

  /// No description provided for @shiftCountedCash.
  ///
  /// In es, this message translates to:
  /// **'Efectivo contado'**
  String get shiftCountedCash;

  /// No description provided for @shiftDifference.
  ///
  /// In es, this message translates to:
  /// **'Diferencia'**
  String get shiftDifference;

  /// No description provided for @shiftNotes.
  ///
  /// In es, this message translates to:
  /// **'Notas'**
  String get shiftNotes;

  /// No description provided for @shiftReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo'**
  String get shiftReason;

  /// No description provided for @shiftHistory.
  ///
  /// In es, this message translates to:
  /// **'Turnos recientes'**
  String get shiftHistory;

  /// No description provided for @errorShiftAlreadyOpen.
  ///
  /// In es, this message translates to:
  /// **'Ya tienes un turno abierto'**
  String get errorShiftAlreadyOpen;

  /// No description provided for @errorNoOpenShift.
  ///
  /// In es, this message translates to:
  /// **'No hay un turno abierto'**
  String get errorNoOpenShift;

  /// No description provided for @errorShiftNotFound.
  ///
  /// In es, this message translates to:
  /// **'Turno no encontrado'**
  String get errorShiftNotFound;

  /// No description provided for @errorLastAdmin.
  ///
  /// In es, this message translates to:
  /// **'Es el último administrador activo de una sede o del sistema. Primero asigna otro administrador a esa sede y repite el cambio.'**
  String get errorLastAdmin;

  /// No description provided for @errorCannotDeleteSelf.
  ///
  /// In es, this message translates to:
  /// **'No puedes eliminar tu propia cuenta'**
  String get errorCannotDeleteSelf;

  /// No description provided for @errorPaymentNotFound.
  ///
  /// In es, this message translates to:
  /// **'Pago no encontrado'**
  String get errorPaymentNotFound;

  /// No description provided for @errorPaymentAlreadyProcessed.
  ///
  /// In es, this message translates to:
  /// **'Este pago ya fue procesado'**
  String get errorPaymentAlreadyProcessed;

  /// No description provided for @errorShiftStillOpen.
  ///
  /// In es, this message translates to:
  /// **'El turno sigue abierto'**
  String get errorShiftStillOpen;

  /// No description provided for @errorShiftAdjustReason.
  ///
  /// In es, this message translates to:
  /// **'Indica el motivo de la corrección'**
  String get errorShiftAdjustReason;

  /// No description provided for @errorInvalidOpeningFloat.
  ///
  /// In es, this message translates to:
  /// **'La base inicial no es válida'**
  String get errorInvalidOpeningFloat;

  /// No description provided for @errorInvalidCountedCash.
  ///
  /// In es, this message translates to:
  /// **'El efectivo contado no es válido'**
  String get errorInvalidCountedCash;

  /// No description provided for @errorInvalidCashMovement.
  ///
  /// In es, this message translates to:
  /// **'El movimiento de caja no es válido'**
  String get errorInvalidCashMovement;

  /// No description provided for @errorCashMovementReason.
  ///
  /// In es, this message translates to:
  /// **'Indica el motivo del movimiento'**
  String get errorCashMovementReason;

  /// No description provided for @errorInvalidDiscount.
  ///
  /// In es, this message translates to:
  /// **'El descuento no es válido'**
  String get errorInvalidDiscount;

  /// No description provided for @errorDiscountReason.
  ///
  /// In es, this message translates to:
  /// **'Indica el motivo del descuento'**
  String get errorDiscountReason;

  /// No description provided for @errorVehicleBlacklisted.
  ///
  /// In es, this message translates to:
  /// **'Este vehículo está bloqueado; un administrador debe desbloquearlo'**
  String get errorVehicleBlacklisted;

  /// No description provided for @vehiclePhone.
  ///
  /// In es, this message translates to:
  /// **'Teléfono del cliente'**
  String get vehiclePhone;

  /// No description provided for @vehiclePhoneHint.
  ///
  /// In es, this message translates to:
  /// **'+57 300 111 2233'**
  String get vehiclePhoneHint;

  /// No description provided for @vehiclePhoneTitle.
  ///
  /// In es, this message translates to:
  /// **'Teléfono para avisos'**
  String get vehiclePhoneTitle;

  /// No description provided for @vehicleAddPhone.
  ///
  /// In es, this message translates to:
  /// **'Agregar teléfono'**
  String get vehicleAddPhone;

  /// No description provided for @vehicleEditPhone.
  ///
  /// In es, this message translates to:
  /// **'Editar teléfono'**
  String get vehicleEditPhone;

  /// No description provided for @vehicleOwner.
  ///
  /// In es, this message translates to:
  /// **'Propietario'**
  String get vehicleOwner;

  /// No description provided for @vehicleOwnerNameOptional.
  ///
  /// In es, this message translates to:
  /// **'Nombre del propietario (opcional)'**
  String get vehicleOwnerNameOptional;

  /// No description provided for @vehicleOwnerNameHint.
  ///
  /// In es, this message translates to:
  /// **'Ej. Paul Realpe'**
  String get vehicleOwnerNameHint;

  /// No description provided for @vehicleOwnerTitle.
  ///
  /// In es, this message translates to:
  /// **'Datos del propietario'**
  String get vehicleOwnerTitle;

  /// No description provided for @vehicleOwnerHint.
  ///
  /// In es, this message translates to:
  /// **'Opcional: útil para mensualidades o si dejan llaves.'**
  String get vehicleOwnerHint;

  /// No description provided for @vehicleAddOwner.
  ///
  /// In es, this message translates to:
  /// **'Agregar propietario'**
  String get vehicleAddOwner;

  /// No description provided for @vehicleEditOwner.
  ///
  /// In es, this message translates to:
  /// **'Editar datos del propietario'**
  String get vehicleEditOwner;

  /// No description provided for @errorInvalidOwnerName.
  ///
  /// In es, this message translates to:
  /// **'Escribe el nombre completo (2 a 120 caracteres)'**
  String get errorInvalidOwnerName;

  /// No description provided for @vehicleSendWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'Enviar recibo por WhatsApp'**
  String get vehicleSendWhatsapp;

  /// No description provided for @vehicleWhatsappReady.
  ///
  /// In es, this message translates to:
  /// **'Hola, tu vehículo {plate} está listo para retirar.'**
  String vehicleWhatsappReady(String plate);

  /// No description provided for @vehicleChargeAction.
  ///
  /// In es, this message translates to:
  /// **'Cobrar en caja'**
  String get vehicleChargeAction;

  /// No description provided for @vehicleEvidenceAction.
  ///
  /// In es, this message translates to:
  /// **'Ver evidencias ({count})'**
  String vehicleEvidenceAction(int count);

  /// No description provided for @sessionEvidenceTitle.
  ///
  /// In es, this message translates to:
  /// **'Evidencias de {plate}'**
  String sessionEvidenceTitle(String plate);

  /// No description provided for @sessionEvidenceEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin fotos ni videos para esta sesión'**
  String get sessionEvidenceEmpty;

  /// No description provided for @sessionEvidencePhotoLabel.
  ///
  /// In es, this message translates to:
  /// **'Foto {index}'**
  String sessionEvidencePhotoLabel(int index);

  /// No description provided for @sessionEvidenceVideoLabel.
  ///
  /// In es, this message translates to:
  /// **'Video de {seconds} s'**
  String sessionEvidenceVideoLabel(int seconds);

  /// No description provided for @sessionEvidenceDurationShort.
  ///
  /// In es, this message translates to:
  /// **'{seconds} s'**
  String sessionEvidenceDurationShort(int seconds);

  /// No description provided for @sessionEvidenceOpenFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir la evidencia'**
  String get sessionEvidenceOpenFailed;

  /// No description provided for @sessionEvidenceShort.
  ///
  /// In es, this message translates to:
  /// **'Evidencias ({count})'**
  String sessionEvidenceShort(int count);

  /// No description provided for @vehicleWhatsappReadyAction.
  ///
  /// In es, this message translates to:
  /// **'Avisar que está listo'**
  String get vehicleWhatsappReadyAction;

  /// No description provided for @vehicleWhatsappReceipt.
  ///
  /// In es, this message translates to:
  /// **'Hola, te compartimos el recibo del vehículo {plate}:'**
  String vehicleWhatsappReceipt(String plate);

  /// No description provided for @vehicleWhatsappHello.
  ///
  /// In es, this message translates to:
  /// **'Hola, te escribimos del parqueadero por el vehículo {plate}.'**
  String vehicleWhatsappHello(String plate);

  /// No description provided for @vehicleWhatsappThanks.
  ///
  /// In es, this message translates to:
  /// **'¡Gracias por tu visita!'**
  String get vehicleWhatsappThanks;

  /// No description provided for @errorInvalidPhone.
  ///
  /// In es, this message translates to:
  /// **'Escribe un teléfono válido (7 a 15 dígitos)'**
  String get errorInvalidPhone;

  /// No description provided for @errorWhatsappUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir WhatsApp en este dispositivo'**
  String get errorWhatsappUnavailable;

  /// No description provided for @errorVersionConflict.
  ///
  /// In es, this message translates to:
  /// **'Otra persona cambió este registro. Revisa el conflicto desde el ícono de sincronización.'**
  String get errorVersionConflict;

  /// No description provided for @errorConflictPending.
  ///
  /// In es, this message translates to:
  /// **'Resuelve primero el conflicto pendiente de este registro.'**
  String get errorConflictPending;

  /// No description provided for @errorVersionRequired.
  ///
  /// In es, this message translates to:
  /// **'Actualiza la aplicación para editar este registro.'**
  String get errorVersionRequired;

  /// No description provided for @errorMinVersionRequired.
  ///
  /// In es, this message translates to:
  /// **'Define primero la versión mínima de la app.'**
  String get errorMinVersionRequired;

  /// No description provided for @errorMapsUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir el mapa en este dispositivo'**
  String get errorMapsUnavailable;

  /// No description provided for @bookingDirections.
  ///
  /// In es, this message translates to:
  /// **'Cómo llegar'**
  String get bookingDirections;

  /// No description provided for @vehicleNotes.
  ///
  /// In es, this message translates to:
  /// **'Notas del vehículo'**
  String get vehicleNotes;

  /// No description provided for @vehicleNotesHint.
  ///
  /// In es, this message translates to:
  /// **'Rayones, incidentes, acuerdos…'**
  String get vehicleNotesHint;

  /// No description provided for @vehicleAddNotes.
  ///
  /// In es, this message translates to:
  /// **'Agregar nota'**
  String get vehicleAddNotes;

  /// No description provided for @vehicleEditNotes.
  ///
  /// In es, this message translates to:
  /// **'Editar nota'**
  String get vehicleEditNotes;

  /// No description provided for @vehicleBlacklist.
  ///
  /// In es, this message translates to:
  /// **'Bloquear vehículo'**
  String get vehicleBlacklist;

  /// No description provided for @vehicleUnblock.
  ///
  /// In es, this message translates to:
  /// **'Desbloquear'**
  String get vehicleUnblock;

  /// No description provided for @vehicleBlacklisted.
  ///
  /// In es, this message translates to:
  /// **'Bloqueado'**
  String get vehicleBlacklisted;

  /// No description provided for @vehicleBlacklistTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Bloquear vehículo?'**
  String get vehicleBlacklistTitle;

  /// No description provided for @vehicleBlacklistBody.
  ///
  /// In es, this message translates to:
  /// **'{plate} no podrá ingresar hasta que un administrador lo desbloquee.'**
  String vehicleBlacklistBody(String plate);

  /// No description provided for @vehicleUnblockTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Desbloquear vehículo?'**
  String get vehicleUnblockTitle;

  /// No description provided for @vehicleUnblockBody.
  ///
  /// In es, this message translates to:
  /// **'{plate} podrá volver a ingresar al parqueadero.'**
  String vehicleUnblockBody(String plate);

  /// No description provided for @vehicleHistoryTitle.
  ///
  /// In es, this message translates to:
  /// **'Historial de vehículo'**
  String get vehicleHistoryTitle;

  /// No description provided for @vehicleHistoryAction.
  ///
  /// In es, this message translates to:
  /// **'Ver historial'**
  String get vehicleHistoryAction;

  /// No description provided for @setupTitle.
  ///
  /// In es, this message translates to:
  /// **'Primeros pasos'**
  String get setupTitle;

  /// No description provided for @setupProgress.
  ///
  /// In es, this message translates to:
  /// **'{done} de {total} listos'**
  String setupProgress(int done, int total);

  /// No description provided for @setupCategories.
  ///
  /// In es, this message translates to:
  /// **'Categorías de vehículos'**
  String get setupCategories;

  /// No description provided for @setupCategoriesHint.
  ///
  /// In es, this message translates to:
  /// **'Carros, motos y otros tipos'**
  String get setupCategoriesHint;

  /// No description provided for @setupTariffs.
  ///
  /// In es, this message translates to:
  /// **'Tarifas'**
  String get setupTariffs;

  /// No description provided for @setupTariffsHint.
  ///
  /// In es, this message translates to:
  /// **'Precios por hora, día y noche'**
  String get setupTariffsHint;

  /// No description provided for @setupCapacity.
  ///
  /// In es, this message translates to:
  /// **'Espacios y capacidad'**
  String get setupCapacity;

  /// No description provided for @setupCapacityHint.
  ///
  /// In es, this message translates to:
  /// **'Capacidad en Ajustes o mapa físico'**
  String get setupCapacityHint;

  /// No description provided for @setupIdentity.
  ///
  /// In es, this message translates to:
  /// **'Datos del parqueadero'**
  String get setupIdentity;

  /// No description provided for @setupIdentityHint.
  ///
  /// In es, this message translates to:
  /// **'Dirección y teléfono para recibos y QR'**
  String get setupIdentityHint;

  /// No description provided for @vehicleHistoryPrompt.
  ///
  /// In es, this message translates to:
  /// **'Busca una placa para ver sus entradas y salidas'**
  String get vehicleHistoryPrompt;

  /// No description provided for @vehicleHistoryVisits.
  ///
  /// In es, this message translates to:
  /// **'Visitas'**
  String get vehicleHistoryVisits;

  /// No description provided for @vehicleHistoryTotalSpent.
  ///
  /// In es, this message translates to:
  /// **'Total pagado'**
  String get vehicleHistoryTotalSpent;

  /// No description provided for @vehicleHistoryAllLots.
  ///
  /// In es, this message translates to:
  /// **'Todas las sedes'**
  String get vehicleHistoryAllLots;

  /// No description provided for @vehicleHistoryCurrentLotVisits.
  ///
  /// In es, this message translates to:
  /// **'En esta sede: {count}'**
  String vehicleHistoryCurrentLotVisits(int count);

  /// No description provided for @actionReprintTicket.
  ///
  /// In es, this message translates to:
  /// **'Reimprimir ticket'**
  String get actionReprintTicket;

  /// No description provided for @vehicleHistorySessions.
  ///
  /// In es, this message translates to:
  /// **'Movimientos'**
  String get vehicleHistorySessions;

  /// No description provided for @vehicleHistoryNoSessions.
  ///
  /// In es, this message translates to:
  /// **'Sin movimientos registrados'**
  String get vehicleHistoryNoSessions;

  /// No description provided for @vehicleHistoryDuration.
  ///
  /// In es, this message translates to:
  /// **'Duración: {duration}'**
  String vehicleHistoryDuration(String duration);

  /// No description provided for @vehicleHistoryOpen.
  ///
  /// In es, this message translates to:
  /// **'En curso'**
  String get vehicleHistoryOpen;

  /// No description provided for @navMenu.
  ///
  /// In es, this message translates to:
  /// **'Menú'**
  String get navMenu;

  /// No description provided for @navMenuTooltip.
  ///
  /// In es, this message translates to:
  /// **'Abrir el menú'**
  String get navMenuTooltip;

  /// No description provided for @navMore.
  ///
  /// In es, this message translates to:
  /// **'Más'**
  String get navMore;

  /// No description provided for @navMoreTooltip.
  ///
  /// In es, this message translates to:
  /// **'Más secciones de gestión'**
  String get navMoreTooltip;

  /// No description provided for @settingsDiscardTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Descartar cambios?'**
  String get settingsDiscardTitle;

  /// No description provided for @settingsDiscardBody.
  ///
  /// In es, this message translates to:
  /// **'Hay cambios sin guardar en la configuración.'**
  String get settingsDiscardBody;

  /// No description provided for @settingsDiscard.
  ///
  /// In es, this message translates to:
  /// **'Descartar'**
  String get settingsDiscard;

  /// No description provided for @spotsCapacityHint.
  ///
  /// In es, this message translates to:
  /// **'El mapa debe tener exactamente los espacios configurados en Ajustes.'**
  String get spotsCapacityHint;

  /// No description provided for @spotsGroupCount.
  ///
  /// In es, this message translates to:
  /// **'{drawn} de {target}'**
  String spotsGroupCount(int drawn, int target);

  /// No description provided for @spotsRemaining.
  ///
  /// In es, this message translates to:
  /// **'Faltan {count}'**
  String spotsRemaining(int count);

  /// No description provided for @spotsExcess.
  ///
  /// In es, this message translates to:
  /// **'Sobran {count}'**
  String spotsExcess(int count);

  /// No description provided for @errorSpotCapacityReached.
  ///
  /// In es, this message translates to:
  /// **'Ya dibujaste todos los espacios configurados'**
  String get errorSpotCapacityReached;

  /// No description provided for @errorSpotCapacityRequired.
  ///
  /// In es, this message translates to:
  /// **'No puedes dejar menos espacios que los configurados; ajusta la capacidad en Ajustes'**
  String get errorSpotCapacityRequired;

  /// No description provided for @spotsTitle.
  ///
  /// In es, this message translates to:
  /// **'Mapa del parqueadero'**
  String get spotsTitle;

  /// No description provided for @spotsAdminOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador puede editar el mapa'**
  String get spotsAdminOnly;

  /// No description provided for @spotsAdd.
  ///
  /// In es, this message translates to:
  /// **'Agregar espacio'**
  String get spotsAdd;

  /// No description provided for @spotsHint.
  ///
  /// In es, this message translates to:
  /// **'Arrastra un espacio para moverlo · toca para editar'**
  String get spotsHint;

  /// No description provided for @spotsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay espacios. Agrega el primero para armar el mapa.'**
  String get spotsEmpty;

  /// No description provided for @spotsAddTitle.
  ///
  /// In es, this message translates to:
  /// **'Nuevo espacio'**
  String get spotsAddTitle;

  /// No description provided for @spotsCode.
  ///
  /// In es, this message translates to:
  /// **'Código'**
  String get spotsCode;

  /// No description provided for @spotsGroup.
  ///
  /// In es, this message translates to:
  /// **'Grupo'**
  String get spotsGroup;

  /// No description provided for @spotsActive.
  ///
  /// In es, this message translates to:
  /// **'Disponible'**
  String get spotsActive;

  /// No description provided for @spotsActiveHint.
  ///
  /// In es, this message translates to:
  /// **'Desactívalo para mantenimiento'**
  String get spotsActiveHint;

  /// No description provided for @spotsReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo del mantenimiento (opcional)'**
  String get spotsReason;

  /// No description provided for @spotsReasonHint.
  ///
  /// In es, this message translates to:
  /// **'Ej. fuga de aceite, pintura, vidrio roto'**
  String get spotsReasonHint;

  /// No description provided for @spotsReasonInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe al menos 3 caracteres o déjalo vacío'**
  String get spotsReasonInvalid;

  /// No description provided for @spotsHistory.
  ///
  /// In es, this message translates to:
  /// **'Ver historial'**
  String get spotsHistory;

  /// No description provided for @spotsHistoryTitle.
  ///
  /// In es, this message translates to:
  /// **'Historial de {code}'**
  String spotsHistoryTitle(String code);

  /// No description provided for @spotsHistoryEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin cambios de estado'**
  String get spotsHistoryEmpty;

  /// No description provided for @spotsHistorySystem.
  ///
  /// In es, this message translates to:
  /// **'Sistema'**
  String get spotsHistorySystem;

  /// No description provided for @spotsDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar espacio'**
  String get spotsDelete;

  /// No description provided for @spotsDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar el espacio?'**
  String get spotsDeleteTitle;

  /// No description provided for @spotsDeleteBody.
  ///
  /// In es, this message translates to:
  /// **'El espacio {code} saldrá del mapa. El historial se conserva.'**
  String spotsDeleteBody(String code);

  /// No description provided for @spotsDragHere.
  ///
  /// In es, this message translates to:
  /// **'Suelta aquí'**
  String get spotsDragHere;

  /// No description provided for @errorSpotCodeTaken.
  ///
  /// In es, this message translates to:
  /// **'Ya existe un espacio con ese código'**
  String get errorSpotCodeTaken;

  /// No description provided for @errorSpotCellTaken.
  ///
  /// In es, this message translates to:
  /// **'Esa celda ya está ocupada'**
  String get errorSpotCellTaken;

  /// No description provided for @errorSpotTaken.
  ///
  /// In es, this message translates to:
  /// **'Ese espacio ya está ocupado'**
  String get errorSpotTaken;

  /// No description provided for @errorSpotOutOfService.
  ///
  /// In es, this message translates to:
  /// **'Ese espacio está fuera de servicio'**
  String get errorSpotOutOfService;

  /// No description provided for @errorSpotOccupied.
  ///
  /// In es, this message translates to:
  /// **'No puedes eliminar un espacio con un vehículo dentro'**
  String get errorSpotOccupied;

  /// No description provided for @errorSpotGroup.
  ///
  /// In es, this message translates to:
  /// **'El espacio no corresponde al tipo de vehículo'**
  String get errorSpotGroup;

  /// No description provided for @errorSpotCodeInvalid.
  ///
  /// In es, this message translates to:
  /// **'Código inválido (A-Z, 0-9 y guion; máximo 16)'**
  String get errorSpotCodeInvalid;

  /// No description provided for @errorSpotNotFound.
  ///
  /// In es, this message translates to:
  /// **'El espacio no existe'**
  String get errorSpotNotFound;

  /// No description provided for @settingsSectionIdentity.
  ///
  /// In es, this message translates to:
  /// **'Identidad'**
  String get settingsSectionIdentity;

  /// No description provided for @settingsSectionSpaces.
  ///
  /// In es, this message translates to:
  /// **'Espacios y mapa'**
  String get settingsSectionSpaces;

  /// No description provided for @settingsSectionEvidence.
  ///
  /// In es, this message translates to:
  /// **'Evidencia'**
  String get settingsSectionEvidence;

  /// No description provided for @settingsSectionEmergency.
  ///
  /// In es, this message translates to:
  /// **'Emergencias'**
  String get settingsSectionEmergency;

  /// No description provided for @settingsPolicePhone.
  ///
  /// In es, this message translates to:
  /// **'Cuadrante de policía más cercano'**
  String get settingsPolicePhone;

  /// No description provided for @settingsPolicePhoneHint.
  ///
  /// In es, this message translates to:
  /// **'Se usa en el botón de emergencia. Si lo dejas vacío, se llamará al 123.'**
  String get settingsPolicePhoneHint;

  /// No description provided for @errorInvalidEmergencyPhone.
  ///
  /// In es, this message translates to:
  /// **'Escribe un número válido (3 a 15 dígitos)'**
  String get errorInvalidEmergencyPhone;

  /// No description provided for @settingsSectionPreferences.
  ///
  /// In es, this message translates to:
  /// **'Preferencias'**
  String get settingsSectionPreferences;

  /// No description provided for @settingsCurrency.
  ///
  /// In es, this message translates to:
  /// **'Moneda'**
  String get settingsCurrency;

  /// No description provided for @settingsCurrencyHint.
  ///
  /// In es, this message translates to:
  /// **'Los montos se guardan en la unidad menor de la moneda (COP pesos, USD y BRL centavos). Solo se puede cambiar mientras la sede no tenga movimientos ni tarifas.'**
  String get settingsCurrencyHint;

  /// No description provided for @currencyCop.
  ///
  /// In es, this message translates to:
  /// **'Peso colombiano (COP)'**
  String get currencyCop;

  /// No description provided for @currencyUsd.
  ///
  /// In es, this message translates to:
  /// **'Dólar estadounidense (USD)'**
  String get currencyUsd;

  /// No description provided for @languageTooltip.
  ///
  /// In es, this message translates to:
  /// **'Idioma'**
  String get languageTooltip;

  /// No description provided for @languageSystem.
  ///
  /// In es, this message translates to:
  /// **'Sistema'**
  String get languageSystem;

  /// No description provided for @languageSpanish.
  ///
  /// In es, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// No description provided for @languageEnglish.
  ///
  /// In es, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @settingsSectionLegal.
  ///
  /// In es, this message translates to:
  /// **'Políticas y contrato'**
  String get settingsSectionLegal;

  /// No description provided for @settingsLegalPolicy.
  ///
  /// In es, this message translates to:
  /// **'Texto de políticas y contrato de servicio'**
  String get settingsLegalPolicy;

  /// No description provided for @settingsLegalPolicyHint.
  ///
  /// In es, this message translates to:
  /// **'Se muestra al cliente en la página de evidencias. El texto admite etiquetas para el nombre, la dirección, el horario y el teléfono.'**
  String get settingsLegalPolicyHint;

  /// No description provided for @settingsLegalReset.
  ///
  /// In es, this message translates to:
  /// **'Restaurar plantilla'**
  String get settingsLegalReset;

  /// No description provided for @settingsLegalResetDone.
  ///
  /// In es, this message translates to:
  /// **'Plantilla restaurada'**
  String get settingsLegalResetDone;

  /// No description provided for @settingsLegalPreview.
  ///
  /// In es, this message translates to:
  /// **'Vista previa'**
  String get settingsLegalPreview;

  /// No description provided for @settingsLegalPreviewTitle.
  ///
  /// In es, this message translates to:
  /// **'Vista previa de las políticas'**
  String get settingsLegalPreviewTitle;

  /// No description provided for @settingsLegalEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin texto. Usa la plantilla o escribe tus políticas.'**
  String get settingsLegalEmpty;

  /// No description provided for @settingsSectionMessaging.
  ///
  /// In es, this message translates to:
  /// **'Mensajería'**
  String get settingsSectionMessaging;

  /// No description provided for @settingsOutOfServiceMapHint.
  ///
  /// In es, this message translates to:
  /// **'{count} bahía(s) en mantenimiento · se controla en el mapa'**
  String settingsOutOfServiceMapHint(int count);

  /// No description provided for @settingsOutOfServiceHint.
  ///
  /// In es, this message translates to:
  /// **'Se descuentan de los espacios disponibles'**
  String get settingsOutOfServiceHint;

  /// No description provided for @settingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Configuración del parqueadero'**
  String get settingsTitle;

  /// No description provided for @settingsCarCapacity.
  ///
  /// In es, this message translates to:
  /// **'Espacios para carros y camionetas'**
  String get settingsCarCapacity;

  /// No description provided for @settingsMotoCapacity.
  ///
  /// In es, this message translates to:
  /// **'Espacios para motos'**
  String get settingsMotoCapacity;

  /// No description provided for @settingsCarOutOfService.
  ///
  /// In es, this message translates to:
  /// **'Carros fuera de servicio'**
  String get settingsCarOutOfService;

  /// No description provided for @settingsMotoOutOfService.
  ///
  /// In es, this message translates to:
  /// **'Motos fuera de servicio'**
  String get settingsMotoOutOfService;

  /// No description provided for @settingsOutOfServiceTooMany.
  ///
  /// In es, this message translates to:
  /// **'No puede superar la capacidad configurada'**
  String get settingsOutOfServiceTooMany;

  /// No description provided for @capacityOutOfService.
  ///
  /// In es, this message translates to:
  /// **'{count} fuera de servicio'**
  String capacityOutOfService(int count);

  /// No description provided for @slotMaintenance.
  ///
  /// In es, this message translates to:
  /// **'Mantenimiento'**
  String get slotMaintenance;

  /// No description provided for @slotMaintenanceShort.
  ///
  /// In es, this message translates to:
  /// **'Mant.'**
  String get slotMaintenanceShort;

  /// No description provided for @settingsKeyCapacity.
  ///
  /// In es, this message translates to:
  /// **'Máximo de vehículos con llaves'**
  String get settingsKeyCapacity;

  /// No description provided for @settingsReservationGrace.
  ///
  /// In es, this message translates to:
  /// **'Tolerancia de reservas (min)'**
  String get settingsReservationGrace;

  /// No description provided for @settingsReservationGraceHint.
  ///
  /// In es, this message translates to:
  /// **'Minutos de gracia tras el vencimiento para que el cliente llegue; 0 la desactiva.'**
  String get settingsReservationGraceHint;

  /// No description provided for @settingsCapacityHint.
  ///
  /// In es, this message translates to:
  /// **'0 = sin límite'**
  String get settingsCapacityHint;

  /// No description provided for @errorParkingFull.
  ///
  /// In es, this message translates to:
  /// **'No hay espacios disponibles para este tipo de vehículo'**
  String get errorParkingFull;

  /// No description provided for @errorKeysFull.
  ///
  /// In es, this message translates to:
  /// **'Se alcanzó el máximo de vehículos que pueden dejar las llaves'**
  String get errorKeysFull;

  /// No description provided for @settingsEvidenceRetention.
  ///
  /// In es, this message translates to:
  /// **'Retención de evidencias (días)'**
  String get settingsEvidenceRetention;

  /// No description provided for @settingsEvidenceRetentionHint.
  ///
  /// In es, this message translates to:
  /// **'0 = conservar siempre. Las fotos más antiguas se borran automáticamente.'**
  String get settingsEvidenceRetentionHint;

  /// No description provided for @settingsWhatsappAuto.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp automático'**
  String get settingsWhatsappAuto;

  /// No description provided for @settingsWhatsappAutoHint.
  ///
  /// In es, this message translates to:
  /// **'Envía los avisos por la API de WhatsApp (requiere credenciales en el servidor). Si está apagado, se abre WhatsApp en el teléfono.'**
  String get settingsWhatsappAutoHint;

  /// No description provided for @whatsappQueued.
  ///
  /// In es, this message translates to:
  /// **'Mensaje en cola de WhatsApp'**
  String get whatsappQueued;

  /// No description provided for @errorWhatsappDisabled.
  ///
  /// In es, this message translates to:
  /// **'El WhatsApp automático está desactivado en esta sede'**
  String get errorWhatsappDisabled;

  /// No description provided for @settingsName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get settingsName;

  /// No description provided for @settingsAddress.
  ///
  /// In es, this message translates to:
  /// **'Dirección'**
  String get settingsAddress;

  /// No description provided for @settingsSchedule.
  ///
  /// In es, this message translates to:
  /// **'Horario'**
  String get settingsSchedule;

  /// No description provided for @settingsPhone.
  ///
  /// In es, this message translates to:
  /// **'Teléfono'**
  String get settingsPhone;

  /// No description provided for @settingsWebsite.
  ///
  /// In es, this message translates to:
  /// **'Sitio web'**
  String get settingsWebsite;

  /// No description provided for @settingsWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'Número de WhatsApp'**
  String get settingsWhatsapp;

  /// No description provided for @settingsSaved.
  ///
  /// In es, this message translates to:
  /// **'Configuración guardada'**
  String get settingsSaved;

  /// No description provided for @settingsUnsavedChanges.
  ///
  /// In es, this message translates to:
  /// **'Cambios sin guardar'**
  String get settingsUnsavedChanges;

  /// No description provided for @settingsCoverSection.
  ///
  /// In es, this message translates to:
  /// **'Portada de la página pública'**
  String get settingsCoverSection;

  /// No description provided for @settingsCoverHint.
  ///
  /// In es, this message translates to:
  /// **'Una foto ancha del parqueadero se muestra en la página de reservas.'**
  String get settingsCoverHint;

  /// No description provided for @settingsCoverConfigured.
  ///
  /// In es, this message translates to:
  /// **'Portada configurada. Puedes reemplazarla cuando quieras.'**
  String get settingsCoverConfigured;

  /// No description provided for @settingsCoverPick.
  ///
  /// In es, this message translates to:
  /// **'Elegir portada'**
  String get settingsCoverPick;

  /// No description provided for @settingsLogoSection.
  ///
  /// In es, this message translates to:
  /// **'Logo'**
  String get settingsLogoSection;

  /// No description provided for @settingsLogoPick.
  ///
  /// In es, this message translates to:
  /// **'Elegir logo'**
  String get settingsLogoPick;

  /// No description provided for @settingsWebsiteInvalid.
  ///
  /// In es, this message translates to:
  /// **'Ingresa una URL válida'**
  String get settingsWebsiteInvalid;

  /// No description provided for @contactTitle.
  ///
  /// In es, this message translates to:
  /// **'Contacto'**
  String get contactTitle;

  /// No description provided for @contactWhatsApp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp'**
  String get contactWhatsApp;

  /// No description provided for @whatsappTooltip.
  ///
  /// In es, this message translates to:
  /// **'Escribir por WhatsApp'**
  String get whatsappTooltip;

  /// No description provided for @loginSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión para continuar'**
  String get loginSubtitle;

  /// No description provided for @loginUsername.
  ///
  /// In es, this message translates to:
  /// **'Usuario'**
  String get loginUsername;

  /// No description provided for @loginPin.
  ///
  /// In es, this message translates to:
  /// **'PIN'**
  String get loginPin;

  /// No description provided for @loginSubmit.
  ///
  /// In es, this message translates to:
  /// **'Ingresar'**
  String get loginSubmit;

  /// No description provided for @loginFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo iniciar sesión'**
  String get loginFailed;

  /// No description provided for @homeGreeting.
  ///
  /// In es, this message translates to:
  /// **'Hola, {name}'**
  String homeGreeting(String name);

  /// No description provided for @roleAdmin.
  ///
  /// In es, this message translates to:
  /// **'Administrador'**
  String get roleAdmin;

  /// No description provided for @roleOperator.
  ///
  /// In es, this message translates to:
  /// **'Operador'**
  String get roleOperator;

  /// No description provided for @homeTodayEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin movimientos hoy'**
  String get homeTodayEmpty;

  /// No description provided for @homeToday.
  ///
  /// In es, this message translates to:
  /// **'Hoy'**
  String get homeToday;

  /// No description provided for @homeTodayEntries.
  ///
  /// In es, this message translates to:
  /// **'Entradas'**
  String get homeTodayEntries;

  /// No description provided for @homeTodayExits.
  ///
  /// In es, this message translates to:
  /// **'Salidas'**
  String get homeTodayExits;

  /// No description provided for @homeTodayCash.
  ///
  /// In es, this message translates to:
  /// **'Efectivo'**
  String get homeTodayCash;

  /// No description provided for @homeTodayPasses.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades'**
  String get homeTodayPasses;

  /// No description provided for @homeTrend.
  ///
  /// In es, this message translates to:
  /// **'Tendencia'**
  String get homeTrend;

  /// No description provided for @homeTrendHint.
  ///
  /// In es, this message translates to:
  /// **'Últimos 7 días'**
  String get homeTrendHint;

  /// No description provided for @homeTrendRange.
  ///
  /// In es, this message translates to:
  /// **'{start} – {end}'**
  String homeTrendRange(String start, String end);

  /// No description provided for @homeTrendTotal.
  ///
  /// In es, this message translates to:
  /// **'Ingresos'**
  String get homeTrendTotal;

  /// No description provided for @homeTrendEntries.
  ///
  /// In es, this message translates to:
  /// **'Entradas'**
  String get homeTrendEntries;

  /// No description provided for @homeTrendExits.
  ///
  /// In es, this message translates to:
  /// **'Salidas'**
  String get homeTrendExits;

  /// No description provided for @homeTrendOpenReports.
  ///
  /// In es, this message translates to:
  /// **'Abrir reportes'**
  String get homeTrendOpenReports;

  /// No description provided for @homeTrendEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin movimientos en los últimos días'**
  String get homeTrendEmpty;

  /// No description provided for @homeTrendUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Tendencia no disponible'**
  String get homeTrendUnavailable;

  /// No description provided for @homeTrendDay.
  ///
  /// In es, this message translates to:
  /// **'{date}: {amount} · {entries} entradas · {exits} salidas'**
  String homeTrendDay(String date, String amount, int entries, int exits);

  /// No description provided for @homeTrendVsPrevious.
  ///
  /// In es, this message translates to:
  /// **'{delta} vs semana anterior'**
  String homeTrendVsPrevious(String delta);

  /// No description provided for @homeTrendFlat.
  ///
  /// In es, this message translates to:
  /// **'Igual que la semana anterior'**
  String get homeTrendFlat;

  /// No description provided for @homeStaleData.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión · datos guardados de las {time}'**
  String homeStaleData(String time);

  /// No description provided for @homeCapacityTitle.
  ///
  /// In es, this message translates to:
  /// **'Capacidad del parqueadero'**
  String get homeCapacityTitle;

  /// No description provided for @homeCapacityCars.
  ///
  /// In es, this message translates to:
  /// **'Carros y camionetas'**
  String get homeCapacityCars;

  /// No description provided for @homeCapacityMotos.
  ///
  /// In es, this message translates to:
  /// **'Motos'**
  String get homeCapacityMotos;

  /// No description provided for @homeCapacityKeys.
  ///
  /// In es, this message translates to:
  /// **'Vehículos con llaves'**
  String get homeCapacityKeys;

  /// No description provided for @homeReservedCount.
  ///
  /// In es, this message translates to:
  /// **'{count} reservados'**
  String homeReservedCount(int count);

  /// No description provided for @homeReservationsActive.
  ///
  /// In es, this message translates to:
  /// **'{count} reservas activas'**
  String homeReservationsActive(int count);

  /// No description provided for @homeReservationsExpiring.
  ///
  /// In es, this message translates to:
  /// **'{count} por vencer'**
  String homeReservationsExpiring(int count);

  /// No description provided for @homeSeeReservations.
  ///
  /// In es, this message translates to:
  /// **'Ver reservas'**
  String get homeSeeReservations;

  /// No description provided for @homeNoLimit.
  ///
  /// In es, this message translates to:
  /// **'sin límite'**
  String get homeNoLimit;

  /// No description provided for @homeInsideSeeAll.
  ///
  /// In es, this message translates to:
  /// **'Ver todos'**
  String get homeInsideSeeAll;

  /// No description provided for @spotLabel.
  ///
  /// In es, this message translates to:
  /// **'Espacio {code}'**
  String spotLabel(String code);

  /// No description provided for @slotNoSpotAssignedOne.
  ///
  /// In es, this message translates to:
  /// **'1 vehículo sin espacio asignado'**
  String get slotNoSpotAssignedOne;

  /// No description provided for @slotNoSpotAssigned.
  ///
  /// In es, this message translates to:
  /// **'{count} vehículos sin espacio asignado'**
  String slotNoSpotAssigned(int count);

  /// No description provided for @slotBoardTitle.
  ///
  /// In es, this message translates to:
  /// **'Mapa de espacios'**
  String get slotBoardTitle;

  /// No description provided for @slotBoardFree.
  ///
  /// In es, this message translates to:
  /// **'{count} libres'**
  String slotBoardFree(int count);

  /// Screen-reader label of a bay group header: free bays out of total capacity.
  ///
  /// In es, this message translates to:
  /// **'{count} libres de {total}'**
  String slotBoardFreeTotal(int count, int total);

  /// No description provided for @slotBoardAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get slotBoardAll;

  /// No description provided for @slotBoardCars.
  ///
  /// In es, this message translates to:
  /// **'Carros'**
  String get slotBoardCars;

  /// No description provided for @slotBoardMotos.
  ///
  /// In es, this message translates to:
  /// **'Motos'**
  String get slotBoardMotos;

  /// No description provided for @slotBoardHolds.
  ///
  /// In es, this message translates to:
  /// **'Reservas'**
  String get slotBoardHolds;

  /// No description provided for @slotBoardHeavy.
  ///
  /// In es, this message translates to:
  /// **'Pesados'**
  String get slotBoardHeavy;

  /// No description provided for @slotEstimateUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo calcular la tarifa'**
  String get slotEstimateUnavailable;

  /// No description provided for @slotBoardEmpty.
  ///
  /// In es, this message translates to:
  /// **'Configura los espacios del parqueadero en Ajustes'**
  String get slotBoardEmpty;

  /// No description provided for @slotBoardConfigure.
  ///
  /// In es, this message translates to:
  /// **'Configurar'**
  String get slotBoardConfigure;

  /// No description provided for @slotBoardNoHolds.
  ///
  /// In es, this message translates to:
  /// **'No hay reservas activas'**
  String get slotBoardNoHolds;

  /// No description provided for @slotFree.
  ///
  /// In es, this message translates to:
  /// **'Libre'**
  String get slotFree;

  /// No description provided for @slotOccupied.
  ///
  /// In es, this message translates to:
  /// **'Ocupado'**
  String get slotOccupied;

  /// No description provided for @slotReserved.
  ///
  /// In es, this message translates to:
  /// **'Reservado'**
  String get slotReserved;

  /// No description provided for @slotEstimate.
  ///
  /// In es, this message translates to:
  /// **'Tarifa estimada'**
  String get slotEstimate;

  /// No description provided for @homeSummary.
  ///
  /// In es, this message translates to:
  /// **'Resumen'**
  String get homeSummary;

  /// No description provided for @homeOccupancy.
  ///
  /// In es, this message translates to:
  /// **'Vehículos dentro'**
  String get homeOccupancy;

  /// No description provided for @homeOccupancyUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Ocupación no disponible'**
  String get homeOccupancyUnavailable;

  /// No description provided for @homeEntryHint.
  ///
  /// In es, this message translates to:
  /// **'Registrar un vehículo que llega'**
  String get homeEntryHint;

  /// No description provided for @homeExitHint.
  ///
  /// In es, this message translates to:
  /// **'Cobrar y cerrar una estadía'**
  String get homeExitHint;

  /// No description provided for @homeManagement.
  ///
  /// In es, this message translates to:
  /// **'Gestión'**
  String get homeManagement;

  /// No description provided for @homeRefreshTooltip.
  ///
  /// In es, this message translates to:
  /// **'Actualizar ocupación'**
  String get homeRefreshTooltip;

  /// No description provided for @plateLabel.
  ///
  /// In es, this message translates to:
  /// **'Placa'**
  String get plateLabel;

  /// No description provided for @plateKeypadTooltip.
  ///
  /// In es, this message translates to:
  /// **'Teclado en pantalla'**
  String get plateKeypadTooltip;

  /// No description provided for @plateKeypadBackspace.
  ///
  /// In es, this message translates to:
  /// **'Borrar'**
  String get plateKeypadBackspace;

  /// No description provided for @plateKeypadClear.
  ///
  /// In es, this message translates to:
  /// **'Limpiar'**
  String get plateKeypadClear;

  /// No description provided for @plateHint.
  ///
  /// In es, this message translates to:
  /// **'ABC123'**
  String get plateHint;

  /// No description provided for @plateScanTooltip.
  ///
  /// In es, this message translates to:
  /// **'Escanear placa con la cámara'**
  String get plateScanTooltip;

  /// No description provided for @plateDetected.
  ///
  /// In es, this message translates to:
  /// **'Placa detectada: {plate}'**
  String plateDetected(String plate);

  /// No description provided for @checkInTitle.
  ///
  /// In es, this message translates to:
  /// **'Registrar entrada'**
  String get checkInTitle;

  /// No description provided for @lookupLoading.
  ///
  /// In es, this message translates to:
  /// **'Buscando vehículo'**
  String get lookupLoading;

  /// No description provided for @lookupError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo consultar el vehículo: {message}'**
  String lookupError(String message);

  /// No description provided for @registeredVehicle.
  ///
  /// In es, this message translates to:
  /// **'Vehículo registrado'**
  String get registeredVehicle;

  /// No description provided for @newVehicle.
  ///
  /// In es, this message translates to:
  /// **'Vehículo nuevo'**
  String get newVehicle;

  /// No description provided for @fieldCategory.
  ///
  /// In es, this message translates to:
  /// **'Categoría'**
  String get fieldCategory;

  /// No description provided for @fieldColor.
  ///
  /// In es, this message translates to:
  /// **'Color'**
  String get fieldColor;

  /// No description provided for @fieldBrand.
  ///
  /// In es, this message translates to:
  /// **'Marca'**
  String get fieldBrand;

  /// No description provided for @fieldPlate.
  ///
  /// In es, this message translates to:
  /// **'Placa'**
  String get fieldPlate;

  /// No description provided for @fieldName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get fieldName;

  /// No description provided for @fieldVehicle.
  ///
  /// In es, this message translates to:
  /// **'Vehículo'**
  String get fieldVehicle;

  /// No description provided for @fieldAmount.
  ///
  /// In es, this message translates to:
  /// **'Valor'**
  String get fieldAmount;

  /// No description provided for @fieldType.
  ///
  /// In es, this message translates to:
  /// **'Tipo'**
  String get fieldType;

  /// No description provided for @fieldStartDate.
  ///
  /// In es, this message translates to:
  /// **'Fecha de inicio'**
  String get fieldStartDate;

  /// No description provided for @fieldEndDate.
  ///
  /// In es, this message translates to:
  /// **'Fecha de fin'**
  String get fieldEndDate;

  /// No description provided for @fieldDisplayName.
  ///
  /// In es, this message translates to:
  /// **'Nombre para mostrar'**
  String get fieldDisplayName;

  /// No description provided for @fieldRole.
  ///
  /// In es, this message translates to:
  /// **'Rol'**
  String get fieldRole;

  /// No description provided for @categoryRequiredHelper.
  ///
  /// In es, this message translates to:
  /// **'Obligatoria para registrar esta placa'**
  String get categoryRequiredHelper;

  /// No description provided for @colorOptional.
  ///
  /// In es, this message translates to:
  /// **'Color (opcional)'**
  String get colorOptional;

  /// No description provided for @brandOptional.
  ///
  /// In es, this message translates to:
  /// **'Marca (opcional)'**
  String get brandOptional;

  /// No description provided for @photosTitle.
  ///
  /// In es, this message translates to:
  /// **'Fotos de evidencia ({count}/{max})'**
  String photosTitle(int count, int max);

  /// No description provided for @addPhoto.
  ///
  /// In es, this message translates to:
  /// **'Agregar foto'**
  String get addPhoto;

  /// No description provided for @removePhoto.
  ///
  /// In es, this message translates to:
  /// **'Quitar foto'**
  String get removePhoto;

  /// No description provided for @photoLabel.
  ///
  /// In es, this message translates to:
  /// **'Foto {index}'**
  String photoLabel(int index);

  /// No description provided for @photosMaxReached.
  ///
  /// In es, this message translates to:
  /// **'Máximo {max} fotos por entrada'**
  String photosMaxReached(int max);

  /// No description provided for @checkInRepeat.
  ///
  /// In es, this message translates to:
  /// **'Repetir entrada {plate}'**
  String checkInRepeat(String plate);

  /// No description provided for @checkInAlreadyInside.
  ///
  /// In es, this message translates to:
  /// **'Este vehículo ya figura dentro ({plate}). Verifica antes de registrarlo de nuevo.'**
  String checkInAlreadyInside(String plate);

  /// No description provided for @checkInLeftKeys.
  ///
  /// In es, this message translates to:
  /// **'Deja las llaves'**
  String get checkInLeftKeys;

  /// No description provided for @checkInLeftKeysHint.
  ///
  /// In es, this message translates to:
  /// **'Se guardan en recepción'**
  String get checkInLeftKeysHint;

  /// No description provided for @checkInLeftKeysShort.
  ///
  /// In es, this message translates to:
  /// **'Llaves'**
  String get checkInLeftKeysShort;

  /// No description provided for @checkInSubmit.
  ///
  /// In es, this message translates to:
  /// **'Registrar entrada'**
  String get checkInSubmit;

  /// No description provided for @checkInSpotTitle.
  ///
  /// In es, this message translates to:
  /// **'Espacio'**
  String get checkInSpotTitle;

  /// No description provided for @checkInSpotAuto.
  ///
  /// In es, this message translates to:
  /// **'Automático (primer libre)'**
  String get checkInSpotAuto;

  /// No description provided for @checkInSpotNone.
  ///
  /// In es, this message translates to:
  /// **'Sin espacios libres para este grupo'**
  String get checkInSpotNone;

  /// No description provided for @checkInSuccessSpot.
  ///
  /// In es, this message translates to:
  /// **'Entrada registrada · {plate} en {spot}'**
  String checkInSuccessSpot(String plate, String spot);

  /// No description provided for @videoEvidenceTitle.
  ///
  /// In es, this message translates to:
  /// **'Video de evidencia (opcional)'**
  String get videoEvidenceTitle;

  /// No description provided for @videoEvidenceHint.
  ///
  /// In es, this message translates to:
  /// **'Graba un recorrido corto del vehículo (máx. 60 s) por si hay reclamos.'**
  String get videoEvidenceHint;

  /// No description provided for @videoPick.
  ///
  /// In es, this message translates to:
  /// **'Elegir video'**
  String get videoPick;

  /// No description provided for @videoRecord.
  ///
  /// In es, this message translates to:
  /// **'Grabar video'**
  String get videoRecord;

  /// No description provided for @videoRecorded.
  ///
  /// In es, this message translates to:
  /// **'Video listo'**
  String get videoRecorded;

  /// No description provided for @videoRecordedHint.
  ///
  /// In es, this message translates to:
  /// **'Se adjuntará al ingreso y respeta la retención de evidencia.'**
  String get videoRecordedHint;

  /// No description provided for @videoRemove.
  ///
  /// In es, this message translates to:
  /// **'Quitar video'**
  String get videoRemove;

  /// No description provided for @videoPickFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo grabar el video'**
  String get videoPickFailed;

  /// No description provided for @errorVideoTooLarge.
  ///
  /// In es, this message translates to:
  /// **'El video debe pesar menos de 50 MB'**
  String get errorVideoTooLarge;

  /// No description provided for @sessionVideos.
  ///
  /// In es, this message translates to:
  /// **'{count} video(s)'**
  String sessionVideos(int count);

  /// No description provided for @checkInSuccess.
  ///
  /// In es, this message translates to:
  /// **'Entrada registrada: {plate}'**
  String checkInSuccess(String plate);

  /// No description provided for @checkInQueued.
  ///
  /// In es, this message translates to:
  /// **'Entrada guardada sin conexión: {plate}'**
  String checkInQueued(String plate);

  /// No description provided for @markExit.
  ///
  /// In es, this message translates to:
  /// **'Marcar salida'**
  String get markExit;

  /// No description provided for @openSessionsTitle.
  ///
  /// In es, this message translates to:
  /// **'Vehículos dentro'**
  String get openSessionsTitle;

  /// No description provided for @openSessionsEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay vehículos en el parqueadero'**
  String get openSessionsEmpty;

  /// No description provided for @sessionEntry.
  ///
  /// In es, this message translates to:
  /// **'Entrada: {time}'**
  String sessionEntry(String time);

  /// No description provided for @sessionPhotos.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{sin fotos} =1{1 foto} other{{count} fotos}}'**
  String sessionPhotos(int count);

  /// No description provided for @statusOpen.
  ///
  /// In es, this message translates to:
  /// **'Dentro'**
  String get statusOpen;

  /// No description provided for @statusPendingSync.
  ///
  /// In es, this message translates to:
  /// **'Pendiente de sincronizar'**
  String get statusPendingSync;

  /// No description provided for @statusClosed.
  ///
  /// In es, this message translates to:
  /// **'Cerrada'**
  String get statusClosed;

  /// No description provided for @checkOutTitle.
  ///
  /// In es, this message translates to:
  /// **'Registrar salida'**
  String get checkOutTitle;

  /// No description provided for @searchPlate.
  ///
  /// In es, this message translates to:
  /// **'Buscar por placa'**
  String get searchPlate;

  /// No description provided for @monthlyPassesSearch.
  ///
  /// In es, this message translates to:
  /// **'Buscar placa o propietario'**
  String get monthlyPassesSearch;

  /// No description provided for @monthlyPassesSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Placa, nombre o teléfono'**
  String get monthlyPassesSearchHint;

  /// No description provided for @checkOutClearSearch.
  ///
  /// In es, this message translates to:
  /// **'Limpiar búsqueda'**
  String get checkOutClearSearch;

  /// No description provided for @scanExitTooltip.
  ///
  /// In es, this message translates to:
  /// **'Escanear QR y registrar salida'**
  String get scanExitTooltip;

  /// No description provided for @scanQrTitle.
  ///
  /// In es, this message translates to:
  /// **'Escanear recibo'**
  String get scanQrTitle;

  /// No description provided for @scanQrHint.
  ///
  /// In es, this message translates to:
  /// **'Apunta la cámara al código QR del recibo'**
  String get scanQrHint;

  /// No description provided for @scanQrTorch.
  ///
  /// In es, this message translates to:
  /// **'Linterna'**
  String get scanQrTorch;

  /// No description provided for @scanQrCameraError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir la cámara. Revisa el permiso.'**
  String get scanQrCameraError;

  /// No description provided for @checkOutScanQr.
  ///
  /// In es, this message translates to:
  /// **'Escanear el QR del recibo'**
  String get checkOutScanQr;

  /// No description provided for @checkOutQrUnreadable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo leer el código QR'**
  String get checkOutQrUnreadable;

  /// No description provided for @checkOutQrNoSession.
  ///
  /// In es, this message translates to:
  /// **'No hay una sesión abierta para {plate}'**
  String checkOutQrNoSession(String plate);

  /// No description provided for @checkOutNoMatch.
  ///
  /// In es, this message translates to:
  /// **'Ninguna placa coincide con «{query}»'**
  String checkOutNoMatch(String query);

  /// No description provided for @checkOutLongStay.
  ///
  /// In es, this message translates to:
  /// **'Más de 24 h'**
  String get checkOutLongStay;

  /// No description provided for @checkOutEstimate.
  ///
  /// In es, this message translates to:
  /// **'Total estimado: {amount}'**
  String checkOutEstimate(String amount);

  /// No description provided for @checkOutPassCovered.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad activa: sin cobro'**
  String get checkOutPassCovered;

  /// No description provided for @checkOutReprintTicket.
  ///
  /// In es, this message translates to:
  /// **'Reimprimir recibo de entrada'**
  String get checkOutReprintTicket;

  /// No description provided for @checkOutCharge.
  ///
  /// In es, this message translates to:
  /// **'Cobrar'**
  String get checkOutCharge;

  /// No description provided for @checkOutChargeTooltip.
  ///
  /// In es, this message translates to:
  /// **'Cobrar salida de {plate}'**
  String checkOutChargeTooltip(String plate);

  /// No description provided for @checkOutConfirm.
  ///
  /// In es, this message translates to:
  /// **'¿Cobrar la salida del vehículo {plate}?'**
  String checkOutConfirm(String plate);

  /// No description provided for @unknownVehicle.
  ///
  /// In es, this message translates to:
  /// **'Vehículo #{id}'**
  String unknownVehicle(int id);

  /// No description provided for @receiptTitle.
  ///
  /// In es, this message translates to:
  /// **'Salida de {plate}'**
  String receiptTitle(String plate);

  /// No description provided for @receiptEntry.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get receiptEntry;

  /// No description provided for @receiptExit.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get receiptExit;

  /// No description provided for @receiptDuration.
  ///
  /// In es, this message translates to:
  /// **'Tiempo'**
  String get receiptDuration;

  /// No description provided for @receiptEstimated.
  ///
  /// In es, this message translates to:
  /// **'Valor estimado'**
  String get receiptEstimated;

  /// No description provided for @receiptEstimateUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Se calcula al cerrar'**
  String get receiptEstimateUnavailable;

  /// No description provided for @receiptAmount.
  ///
  /// In es, this message translates to:
  /// **'Total cobrado'**
  String get receiptAmount;

  /// No description provided for @receiptCashReceived.
  ///
  /// In es, this message translates to:
  /// **'Recibido'**
  String get receiptCashReceived;

  /// No description provided for @receiptChange.
  ///
  /// In es, this message translates to:
  /// **'Cambio'**
  String get receiptChange;

  /// No description provided for @receiptPayment.
  ///
  /// In es, this message translates to:
  /// **'Pago'**
  String get receiptPayment;

  /// No description provided for @receiptDiscount.
  ///
  /// In es, this message translates to:
  /// **'Descuento'**
  String get receiptDiscount;

  /// No description provided for @checkOutSettlement.
  ///
  /// In es, this message translates to:
  /// **'Liquidación'**
  String get checkOutSettlement;

  /// No description provided for @fareTime.
  ///
  /// In es, this message translates to:
  /// **'Tiempo: {duration}'**
  String fareTime(String duration);

  /// No description provided for @fareDays.
  ///
  /// In es, this message translates to:
  /// **'{days} días'**
  String fareDays(int days);

  /// No description provided for @fareDayHours.
  ///
  /// In es, this message translates to:
  /// **'{hours} h × {rate} (día)'**
  String fareDayHours(int hours, String rate);

  /// No description provided for @fareNightHours.
  ///
  /// In es, this message translates to:
  /// **'{hours} h × {rate} (noche)'**
  String fareNightHours(int hours, String rate);

  /// No description provided for @fareDailyCap.
  ///
  /// In es, this message translates to:
  /// **'Tope diario aplicado ({amount})'**
  String fareDailyCap(String amount);

  /// No description provided for @fareTotal.
  ///
  /// In es, this message translates to:
  /// **'Total a cobrar'**
  String get fareTotal;

  /// No description provided for @slotBoardError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo cargar el mapa de espacios'**
  String get slotBoardError;

  /// No description provided for @slotBoardRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get slotBoardRetry;

  /// No description provided for @paymentMethodTitle.
  ///
  /// In es, this message translates to:
  /// **'Método de pago'**
  String get paymentMethodTitle;

  /// No description provided for @paymentCardDebit.
  ///
  /// In es, this message translates to:
  /// **'Débito'**
  String get paymentCardDebit;

  /// No description provided for @paymentCardCredit.
  ///
  /// In es, this message translates to:
  /// **'Crédito'**
  String get paymentCardCredit;

  /// No description provided for @checkoutCashReceived.
  ///
  /// In es, this message translates to:
  /// **'¿Con cuánto paga?'**
  String get checkoutCashReceived;

  /// No description provided for @checkoutCashChange.
  ///
  /// In es, this message translates to:
  /// **'Cambio'**
  String get checkoutCashChange;

  /// No description provided for @checkoutCashShort.
  ///
  /// In es, this message translates to:
  /// **'Falta'**
  String get checkoutCashShort;

  /// No description provided for @checkoutCashShortError.
  ///
  /// In es, this message translates to:
  /// **'El efectivo recibido no cubre el total'**
  String get checkoutCashShortError;

  /// No description provided for @checkoutCardType.
  ///
  /// In es, this message translates to:
  /// **'Tipo de tarjeta'**
  String get checkoutCardType;

  /// No description provided for @paymentCash.
  ///
  /// In es, this message translates to:
  /// **'Efectivo'**
  String get paymentCash;

  /// No description provided for @paymentCard.
  ///
  /// In es, this message translates to:
  /// **'Tarjeta'**
  String get paymentCard;

  /// No description provided for @paymentTransfer.
  ///
  /// In es, this message translates to:
  /// **'Transferencia'**
  String get paymentTransfer;

  /// No description provided for @paymentMonthlyPass.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad'**
  String get paymentMonthlyPass;

  /// No description provided for @paymentExempt.
  ///
  /// In es, this message translates to:
  /// **'Exento'**
  String get paymentExempt;

  /// No description provided for @lostTicket.
  ///
  /// In es, this message translates to:
  /// **'Ticket perdido'**
  String get lostTicket;

  /// No description provided for @lostTicketHint.
  ///
  /// In es, this message translates to:
  /// **'Se cobra la tarifa completa del día.'**
  String get lostTicketHint;

  /// No description provided for @lostTicketReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo (ticket perdido)'**
  String get lostTicketReason;

  /// No description provided for @lostTicketReasonRequired.
  ///
  /// In es, this message translates to:
  /// **'Indica el motivo del ticket perdido'**
  String get lostTicketReasonRequired;

  /// No description provided for @discountAmount.
  ///
  /// In es, this message translates to:
  /// **'Descuento'**
  String get discountAmount;

  /// No description provided for @discountAboveDue.
  ///
  /// In es, this message translates to:
  /// **'El descuento supera lo que falta cobrar en caja ({amount})'**
  String discountAboveDue(String amount);

  /// No description provided for @discountReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo del descuento'**
  String get discountReason;

  /// No description provided for @discountReasonRequired.
  ///
  /// In es, this message translates to:
  /// **'Indica el motivo del descuento'**
  String get discountReasonRequired;

  /// No description provided for @paymentUnknown.
  ///
  /// In es, this message translates to:
  /// **'Otro'**
  String get paymentUnknown;

  /// No description provided for @receiptTicket.
  ///
  /// In es, this message translates to:
  /// **'Ticket'**
  String get receiptTicket;

  /// No description provided for @receiptConfirm.
  ///
  /// In es, this message translates to:
  /// **'Cobrar y cerrar'**
  String get receiptConfirm;

  /// No description provided for @receiptDoneTitle.
  ///
  /// In es, this message translates to:
  /// **'Salida registrada'**
  String get receiptDoneTitle;

  /// No description provided for @receiptQueued.
  ///
  /// In es, this message translates to:
  /// **'Salida guardada sin conexión. El valor se calculará al sincronizar'**
  String get receiptQueued;

  /// No description provided for @durationHoursMinutes.
  ///
  /// In es, this message translates to:
  /// **'{hours} h {minutes} min'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @durationMinutes.
  ///
  /// In es, this message translates to:
  /// **'{minutes} min'**
  String durationMinutes(int minutes);

  /// No description provided for @receiptGenerate.
  ///
  /// In es, this message translates to:
  /// **'Generar recibo'**
  String get receiptGenerate;

  /// No description provided for @receiptView.
  ///
  /// In es, this message translates to:
  /// **'Ver recibo'**
  String get receiptView;

  /// No description provided for @receiptNewCharge.
  ///
  /// In es, this message translates to:
  /// **'Nuevo cobro'**
  String get receiptNewCharge;

  /// No description provided for @receiptEvidenceHint.
  ///
  /// In es, this message translates to:
  /// **'Evidencias del vehículo: escanea (clave: placa)'**
  String get receiptEvidenceHint;

  /// No description provided for @receiptQrHint.
  ///
  /// In es, this message translates to:
  /// **'Presenta este código al salir para registrar la salida'**
  String get receiptQrHint;

  /// No description provided for @receiptClose.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get receiptClose;

  /// No description provided for @printReceipt.
  ///
  /// In es, this message translates to:
  /// **'Imprimir'**
  String get printReceipt;

  /// No description provided for @printSystem.
  ///
  /// In es, this message translates to:
  /// **'Impresora del sistema (PDF)'**
  String get printSystem;

  /// No description provided for @printBluetooth.
  ///
  /// In es, this message translates to:
  /// **'Impresoras Bluetooth'**
  String get printBluetooth;

  /// No description provided for @printScan.
  ///
  /// In es, this message translates to:
  /// **'Buscar impresoras'**
  String get printScan;

  /// No description provided for @printScanning.
  ///
  /// In es, this message translates to:
  /// **'Buscando impresoras...'**
  String get printScanning;

  /// No description provided for @printNoPrinters.
  ///
  /// In es, this message translates to:
  /// **'No se encontraron impresoras Bluetooth'**
  String get printNoPrinters;

  /// No description provided for @printSuccess.
  ///
  /// In es, this message translates to:
  /// **'Recibo enviado a la impresora'**
  String get printSuccess;

  /// No description provided for @printError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo imprimir'**
  String get printError;

  /// No description provided for @receiptPhotos.
  ///
  /// In es, this message translates to:
  /// **'Fotos de evidencia'**
  String get receiptPhotos;

  /// No description provided for @checkInReceiptTitle.
  ///
  /// In es, this message translates to:
  /// **'Entrada registrada'**
  String get checkInReceiptTitle;

  /// No description provided for @receiptGeneratedAt.
  ///
  /// In es, this message translates to:
  /// **'Generado el {time}'**
  String receiptGeneratedAt(String time);

  /// No description provided for @scanTitle.
  ///
  /// In es, this message translates to:
  /// **'Escanear placa'**
  String get scanTitle;

  /// No description provided for @scanCapture.
  ///
  /// In es, this message translates to:
  /// **'Tomar foto de la placa'**
  String get scanCapture;

  /// No description provided for @scanManualHint.
  ///
  /// In es, this message translates to:
  /// **'Escribe la placa manualmente'**
  String get scanManualHint;

  /// No description provided for @scanManual.
  ///
  /// In es, this message translates to:
  /// **'Ingresar manualmente'**
  String get scanManual;

  /// No description provided for @scanEmpty.
  ///
  /// In es, this message translates to:
  /// **'Ingresa una placa antes de confirmar'**
  String get scanEmpty;

  /// No description provided for @categoriesTitle.
  ///
  /// In es, this message translates to:
  /// **'Categorías'**
  String get categoriesTitle;

  /// No description provided for @categorySpotsLeft.
  ///
  /// In es, this message translates to:
  /// **'quedan {count}'**
  String categorySpotsLeft(int count);

  /// No description provided for @categoryNoSpots.
  ///
  /// In es, this message translates to:
  /// **'sin cupo'**
  String get categoryNoSpots;

  /// No description provided for @categoriesEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay categorías'**
  String get categoriesEmpty;

  /// No description provided for @categoryNew.
  ///
  /// In es, this message translates to:
  /// **'Nueva categoría'**
  String get categoryNew;

  /// No description provided for @categoryRename.
  ///
  /// In es, this message translates to:
  /// **'Renombrar categoría'**
  String get categoryRename;

  /// No description provided for @categoryCapacity.
  ///
  /// In es, this message translates to:
  /// **'Capacidad: {count}'**
  String categoryCapacity(int count);

  /// No description provided for @categoryCapacityUnlimited.
  ///
  /// In es, this message translates to:
  /// **'Sin límite de capacidad'**
  String get categoryCapacityUnlimited;

  /// No description provided for @categoryCapacityTitle.
  ///
  /// In es, this message translates to:
  /// **'Capacidad de {name}'**
  String categoryCapacityTitle(String name);

  /// No description provided for @categoryCapacityLabel.
  ///
  /// In es, this message translates to:
  /// **'Capacidad'**
  String get categoryCapacityLabel;

  /// No description provided for @errorCategoryFull.
  ///
  /// In es, this message translates to:
  /// **'La categoría está llena'**
  String get errorCategoryFull;

  /// No description provided for @homeFull.
  ///
  /// In es, this message translates to:
  /// **'Lleno'**
  String get homeFull;

  /// No description provided for @homeFullCategories.
  ///
  /// In es, this message translates to:
  /// **'Categorías llenas: {names}'**
  String homeFullCategories(String names);

  /// No description provided for @reportsOccupancyOf.
  ///
  /// In es, this message translates to:
  /// **'Vehículos dentro: {open} / {capacity}'**
  String reportsOccupancyOf(int open, int capacity);

  /// No description provided for @categoryDeleteTooltip.
  ///
  /// In es, this message translates to:
  /// **'Eliminar categoría {name}'**
  String categoryDeleteTooltip(String name);

  /// No description provided for @categoryDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar categoría?'**
  String get categoryDeleteTitle;

  /// No description provided for @categoryDeleteBody.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará «{name}». Esta acción no se puede deshacer.'**
  String categoryDeleteBody(String name);

  /// No description provided for @categoryAddTooltip.
  ///
  /// In es, this message translates to:
  /// **'Agregar categoría'**
  String get categoryAddTooltip;

  /// No description provided for @categoryFallback.
  ///
  /// In es, this message translates to:
  /// **'Categoría {id}'**
  String categoryFallback(int id);

  /// No description provided for @vehiclesSearch.
  ///
  /// In es, this message translates to:
  /// **'Buscar placa o propietario'**
  String get vehiclesSearch;

  /// No description provided for @vehiclesSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Placa, nombre o teléfono'**
  String get vehiclesSearchHint;

  /// No description provided for @vehiclesNoMatch.
  ///
  /// In es, this message translates to:
  /// **'No hay vehículos para «{query}»'**
  String vehiclesNoMatch(String query);

  /// No description provided for @vehicleCreated.
  ///
  /// In es, this message translates to:
  /// **'Vehículo creado: {plate}'**
  String vehicleCreated(String plate);

  /// No description provided for @vehicleCheckInAction.
  ///
  /// In es, this message translates to:
  /// **'Registrar entrada'**
  String get vehicleCheckInAction;

  /// No description provided for @vehiclesTitle.
  ///
  /// In es, this message translates to:
  /// **'Vehículos'**
  String get vehiclesTitle;

  /// No description provided for @vehiclesEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay vehículos registrados'**
  String get vehiclesEmpty;

  /// No description provided for @vehicleNew.
  ///
  /// In es, this message translates to:
  /// **'Nuevo vehículo'**
  String get vehicleNew;

  /// No description provided for @vehicleAddTooltip.
  ///
  /// In es, this message translates to:
  /// **'Agregar vehículo'**
  String get vehicleAddTooltip;

  /// No description provided for @tariffsTitle.
  ///
  /// In es, this message translates to:
  /// **'Tarifas'**
  String get tariffsTitle;

  /// No description provided for @tariffsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay tarifas'**
  String get tariffsEmpty;

  /// No description provided for @tariffNew.
  ///
  /// In es, this message translates to:
  /// **'Nueva tarifa'**
  String get tariffNew;

  /// No description provided for @tariffAddTooltip.
  ///
  /// In es, this message translates to:
  /// **'Agregar tarifa'**
  String get tariffAddTooltip;

  /// No description provided for @tariffTypeHourly.
  ///
  /// In es, this message translates to:
  /// **'Por hora'**
  String get tariffTypeHourly;

  /// No description provided for @tariffTypeDaily.
  ///
  /// In es, this message translates to:
  /// **'Por día'**
  String get tariffTypeDaily;

  /// No description provided for @tariffTypeNightly.
  ///
  /// In es, this message translates to:
  /// **'Nocturna'**
  String get tariffTypeNightly;

  /// No description provided for @tariffTypeMonthly.
  ///
  /// In es, this message translates to:
  /// **'Mensual'**
  String get tariffTypeMonthly;

  /// No description provided for @tariffStart.
  ///
  /// In es, this message translates to:
  /// **'Inicio (HH:MM)'**
  String get tariffStart;

  /// No description provided for @tariffEnd.
  ///
  /// In es, this message translates to:
  /// **'Fin (HH:MM)'**
  String get tariffEnd;

  /// No description provided for @tariffActiveLabel.
  ///
  /// In es, this message translates to:
  /// **'Tarifa activa'**
  String get tariffActiveLabel;

  /// No description provided for @tariffNotUsed.
  ///
  /// In es, this message translates to:
  /// **'No se cobra: hay otra más antigua activa'**
  String get tariffNotUsed;

  /// No description provided for @tariffDuplicate.
  ///
  /// In es, this message translates to:
  /// **'Ya hay una tarifa activa de este tipo ({amount}) y se seguirá cobrando esa. Desactívala para que se use la nueva.'**
  String tariffDuplicate(String amount);

  /// No description provided for @tariffDeleteTooltip.
  ///
  /// In es, this message translates to:
  /// **'Eliminar tarifa'**
  String get tariffDeleteTooltip;

  /// No description provided for @tariffDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar tarifa?'**
  String get tariffDeleteTitle;

  /// No description provided for @tariffDeleteBody.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará la tarifa {label}. Esta acción no se puede deshacer.'**
  String tariffDeleteBody(String label);

  /// No description provided for @tariffDeactivated.
  ///
  /// In es, this message translates to:
  /// **'Tarifa desactivada'**
  String get tariffDeactivated;

  /// No description provided for @invalidTime.
  ///
  /// In es, this message translates to:
  /// **'Usa el formato HH:MM (24 h)'**
  String get invalidTime;

  /// No description provided for @invalidAmount.
  ///
  /// In es, this message translates to:
  /// **'Ingresa un valor mayor a 0'**
  String get invalidAmount;

  /// No description provided for @usersTitle.
  ///
  /// In es, this message translates to:
  /// **'Usuarios'**
  String get usersTitle;

  /// No description provided for @usersFilterAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get usersFilterAll;

  /// No description provided for @usersFilterEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay usuarios con este filtro'**
  String get usersFilterEmpty;

  /// No description provided for @usersEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay usuarios'**
  String get usersEmpty;

  /// No description provided for @userNew.
  ///
  /// In es, this message translates to:
  /// **'Nuevo usuario'**
  String get userNew;

  /// No description provided for @userAddTooltip.
  ///
  /// In es, this message translates to:
  /// **'Agregar usuario'**
  String get userAddTooltip;

  /// No description provided for @userActions.
  ///
  /// In es, this message translates to:
  /// **'Acciones'**
  String get userActions;

  /// No description provided for @userResetPin.
  ///
  /// In es, this message translates to:
  /// **'Restablecer PIN'**
  String get userResetPin;

  /// No description provided for @userResetPinTitle.
  ///
  /// In es, this message translates to:
  /// **'Nuevo PIN para {name}'**
  String userResetPinTitle(String name);

  /// No description provided for @userNewPin.
  ///
  /// In es, this message translates to:
  /// **'Nuevo PIN (6 dígitos)'**
  String get userNewPin;

  /// No description provided for @userDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar usuario'**
  String get userDelete;

  /// No description provided for @userDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar usuario?'**
  String get userDeleteTitle;

  /// No description provided for @userDeleteBody.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará la cuenta de {name}. Esta acción no se puede deshacer.'**
  String userDeleteBody(String name);

  /// No description provided for @userActiveLabel.
  ///
  /// In es, this message translates to:
  /// **'Usuario activo: {name}'**
  String userActiveLabel(String name);

  /// No description provided for @userDeactivated.
  ///
  /// In es, this message translates to:
  /// **'Usuario {name} desactivado'**
  String userDeactivated(String name);

  /// No description provided for @pinInvalid.
  ///
  /// In es, this message translates to:
  /// **'El PIN debe tener 6 dígitos'**
  String get pinInvalid;

  /// No description provided for @monthlyPassPendingTitle.
  ///
  /// In es, this message translates to:
  /// **'Pagos pendientes'**
  String get monthlyPassPendingTitle;

  /// No description provided for @monthlyPassDue.
  ///
  /// In es, this message translates to:
  /// **'Vence: {date}'**
  String monthlyPassDue(String date);

  /// No description provided for @monthlyPassWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'Avisar por WhatsApp'**
  String get monthlyPassWhatsapp;

  /// No description provided for @monthlyPassWhatsappMessage.
  ///
  /// In es, this message translates to:
  /// **'Hola, te recordamos que la mensualidad del vehículo {plate} vence el {date}.'**
  String monthlyPassWhatsappMessage(String plate, String date);

  /// No description provided for @monthlyPassStatusActive.
  ///
  /// In es, this message translates to:
  /// **'Vigente'**
  String get monthlyPassStatusActive;

  /// No description provided for @monthlyPassStatusUpcoming.
  ///
  /// In es, this message translates to:
  /// **'Próxima'**
  String get monthlyPassStatusUpcoming;

  /// No description provided for @monthlyPassStatusExpired.
  ///
  /// In es, this message translates to:
  /// **'Vencida'**
  String get monthlyPassStatusExpired;

  /// No description provided for @monthlyPassCharge.
  ///
  /// In es, this message translates to:
  /// **'Cobrar'**
  String get monthlyPassCharge;

  /// No description provided for @monthlyPassRenewalMethod.
  ///
  /// In es, this message translates to:
  /// **'Método para renovación'**
  String get monthlyPassRenewalMethod;

  /// No description provided for @monthlyPassAutoRenew.
  ///
  /// In es, this message translates to:
  /// **'Renovación automática'**
  String get monthlyPassAutoRenew;

  /// No description provided for @monthlyPassAutoRenewHint.
  ///
  /// In es, this message translates to:
  /// **'Se renueva por el mismo periodo y valor al vencer'**
  String get monthlyPassAutoRenewHint;

  /// No description provided for @monthlyPassesTitle.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades'**
  String get monthlyPassesTitle;

  /// No description provided for @monthlyPassesNoMatch.
  ///
  /// In es, this message translates to:
  /// **'Ninguna mensualidad coincide con «{query}»'**
  String monthlyPassesNoMatch(String query);

  /// No description provided for @monthlyPassCreated.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad creada'**
  String get monthlyPassCreated;

  /// No description provided for @monthlyPassDeleted.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad eliminada'**
  String get monthlyPassDeleted;

  /// No description provided for @monthlyPassPaymentDone.
  ///
  /// In es, this message translates to:
  /// **'Pago de mensualidad registrado'**
  String get monthlyPassPaymentDone;

  /// No description provided for @monthlyPassRenew.
  ///
  /// In es, this message translates to:
  /// **'Renovar 30 días'**
  String get monthlyPassRenew;

  /// No description provided for @monthlyPassRenewTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Renovar la mensualidad?'**
  String get monthlyPassRenewTitle;

  /// No description provided for @monthlyPassRenewBody.
  ///
  /// In es, this message translates to:
  /// **'Se extenderá hasta {date}, conservando el valor actual.'**
  String monthlyPassRenewBody(String date);

  /// No description provided for @monthlyPassRenewed.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad renovada 30 días'**
  String get monthlyPassRenewed;

  /// No description provided for @monthlyPassesEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay mensualidades'**
  String get monthlyPassesEmpty;

  /// No description provided for @monthlyPassNew.
  ///
  /// In es, this message translates to:
  /// **'Nueva mensualidad'**
  String get monthlyPassNew;

  /// No description provided for @monthlyPassEdit.
  ///
  /// In es, this message translates to:
  /// **'Editar mensualidad'**
  String get monthlyPassEdit;

  /// No description provided for @monthlyPassAddTooltip.
  ///
  /// In es, this message translates to:
  /// **'Agregar mensualidad'**
  String get monthlyPassAddTooltip;

  /// No description provided for @monthlyPassEditTooltip.
  ///
  /// In es, this message translates to:
  /// **'Editar mensualidad de {plate}'**
  String monthlyPassEditTooltip(String plate);

  /// No description provided for @monthlyPassDeleteTooltip.
  ///
  /// In es, this message translates to:
  /// **'Eliminar mensualidad de {plate}'**
  String monthlyPassDeleteTooltip(String plate);

  /// No description provided for @monthlyPassDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar mensualidad?'**
  String get monthlyPassDeleteTitle;

  /// No description provided for @monthlyPassDeleteBody.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará la mensualidad de {plate}. Esta acción no se puede deshacer.'**
  String monthlyPassDeleteBody(String plate);

  /// No description provided for @monthlyPassActiveLabel.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad activa: {plate}'**
  String monthlyPassActiveLabel(String plate);

  /// No description provided for @monthlyPassDeactivated.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad de {plate} desactivada'**
  String monthlyPassDeactivated(String plate);

  /// No description provided for @monthlyPassPeriod.
  ///
  /// In es, this message translates to:
  /// **'{start} – {end}'**
  String monthlyPassPeriod(String start, String end);

  /// No description provided for @selectDate.
  ///
  /// In es, this message translates to:
  /// **'Seleccionar fecha'**
  String get selectDate;

  /// No description provided for @dateRangeInvalid.
  ///
  /// In es, this message translates to:
  /// **'La fecha de fin debe ser posterior a la de inicio'**
  String get dateRangeInvalid;

  /// No description provided for @reportsAllLots.
  ///
  /// In es, this message translates to:
  /// **'Todas las sedes'**
  String get reportsAllLots;

  /// No description provided for @reportsAllLotsHint.
  ///
  /// In es, this message translates to:
  /// **'Suma las ventas de todas las sedes'**
  String get reportsAllLotsHint;

  /// No description provided for @reportsLotTickets.
  ///
  /// In es, this message translates to:
  /// **'{count} salidas'**
  String reportsLotTickets(int count);

  /// No description provided for @reportsLotAverage.
  ///
  /// In es, this message translates to:
  /// **'promedio {amount}'**
  String reportsLotAverage(String amount);

  /// No description provided for @reportsLotShare.
  ///
  /// In es, this message translates to:
  /// **'{percent}% del total'**
  String reportsLotShare(int percent);

  /// No description provided for @reportsByLot.
  ///
  /// In es, this message translates to:
  /// **'Ingresos por sede'**
  String get reportsByLot;

  /// No description provided for @reportsToday.
  ///
  /// In es, this message translates to:
  /// **'Hoy'**
  String get reportsToday;

  /// No description provided for @reportsLast7.
  ///
  /// In es, this message translates to:
  /// **'7 días'**
  String get reportsLast7;

  /// No description provided for @reportsLast30.
  ///
  /// In es, this message translates to:
  /// **'30 días'**
  String get reportsLast30;

  /// No description provided for @reportsThisMonth.
  ///
  /// In es, this message translates to:
  /// **'Este mes'**
  String get reportsThisMonth;

  /// No description provided for @reportsLastMonth.
  ///
  /// In es, this message translates to:
  /// **'Mes anterior'**
  String get reportsLastMonth;

  /// No description provided for @reportsTitle.
  ///
  /// In es, this message translates to:
  /// **'Reportes'**
  String get reportsTitle;

  /// No description provided for @lotSwitchTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambiar de sede'**
  String get lotSwitchTitle;

  /// No description provided for @lotSwitchTooltip.
  ///
  /// In es, this message translates to:
  /// **'Sede actual: {site}. Toca para cambiar.'**
  String lotSwitchTooltip(String site);

  /// No description provided for @reportsRangeTooltip.
  ///
  /// In es, this message translates to:
  /// **'Cambiar rango de fechas'**
  String get reportsRangeTooltip;

  /// No description provided for @reportsVsPrevious.
  ///
  /// In es, this message translates to:
  /// **'{percent} % vs. periodo anterior'**
  String reportsVsPrevious(String percent);

  /// No description provided for @reportsPreviousTotal.
  ///
  /// In es, this message translates to:
  /// **'Antes: {amount}'**
  String reportsPreviousTotal(String amount);

  /// No description provided for @reportsVariationLabel.
  ///
  /// In es, this message translates to:
  /// **'Variación vs. periodo anterior'**
  String get reportsVariationLabel;

  /// No description provided for @reportsPreviousLabel.
  ///
  /// In es, this message translates to:
  /// **'Periodo anterior'**
  String get reportsPreviousLabel;

  /// No description provided for @reportsExportCsv.
  ///
  /// In es, this message translates to:
  /// **'Copiar CSV'**
  String get reportsExportCsv;

  /// No description provided for @reportsCsvCopied.
  ///
  /// In es, this message translates to:
  /// **'CSV copiado al portapapeles'**
  String get reportsCsvCopied;

  /// No description provided for @reportsTotalRevenue.
  ///
  /// In es, this message translates to:
  /// **'Ingresos totales'**
  String get reportsTotalRevenue;

  /// No description provided for @reportsRevenueByDay.
  ///
  /// In es, this message translates to:
  /// **'Ingresos por día'**
  String get reportsRevenueByDay;

  /// No description provided for @reportsReservationsTitle.
  ///
  /// In es, this message translates to:
  /// **'Reservas de cupo'**
  String get reportsReservationsTitle;

  /// No description provided for @reportsReservationsSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Cuántas se crearon en el periodo y cómo terminaron'**
  String get reportsReservationsSubtitle;

  /// No description provided for @reportsReservationsPublic.
  ///
  /// In es, this message translates to:
  /// **'Reservas web'**
  String get reportsReservationsPublic;

  /// No description provided for @reportsReservationsConversion.
  ///
  /// In es, this message translates to:
  /// **'{value}% llegaron a entrar'**
  String reportsReservationsConversion(int value);

  /// No description provided for @reportsReservationsClosed.
  ///
  /// In es, this message translates to:
  /// **'Canceladas o vencidas'**
  String get reportsReservationsClosed;

  /// No description provided for @reportsReservationsClosedHint.
  ///
  /// In es, this message translates to:
  /// **'{cancelled, plural, =1{1 cancelada} other{{cancelled} canceladas}} · {expired, plural, =1{1 vencida} other{{expired} vencidas}}'**
  String reportsReservationsClosedHint(int cancelled, int expired);

  /// No description provided for @reportsReservationsTotal.
  ///
  /// In es, this message translates to:
  /// **'{total} reservas en total · {app} desde recepción · {used} terminaron en entrada'**
  String reportsReservationsTotal(int total, int app, int used);

  /// No description provided for @reportsHourlyTitle.
  ///
  /// In es, this message translates to:
  /// **'Tráfico por hora'**
  String get reportsHourlyTitle;

  /// No description provided for @reportsHourlySubtitle.
  ///
  /// In es, this message translates to:
  /// **'Entradas y salidas en el horario del parqueadero'**
  String get reportsHourlySubtitle;

  /// No description provided for @reportsHourlyPeak.
  ///
  /// In es, this message translates to:
  /// **'Hora pico: {time} · {count} entradas'**
  String reportsHourlyPeak(String time, int count);

  /// No description provided for @reportsHourlyCell.
  ///
  /// In es, this message translates to:
  /// **'{time} · {entries} entradas · {exits} salidas'**
  String reportsHourlyCell(String time, int entries, int exits);

  /// No description provided for @reportsHourlyEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin entradas en el periodo'**
  String get reportsHourlyEmpty;

  /// No description provided for @reportsHourlyPair.
  ///
  /// In es, this message translates to:
  /// **'{entries} entradas · {exits} salidas'**
  String reportsHourlyPair(int entries, int exits);

  /// No description provided for @reportsHourlyLegend.
  ///
  /// In es, this message translates to:
  /// **'La barra muestra las entradas; el detalle incluye las salidas.'**
  String get reportsHourlyLegend;

  /// No description provided for @reportsPassRevenue.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades cobradas'**
  String get reportsPassRevenue;

  /// No description provided for @reportsRevenueByPayment.
  ///
  /// In es, this message translates to:
  /// **'Ingresos por método de pago'**
  String get reportsRevenueByPayment;

  /// No description provided for @reportsTotalDiscounts.
  ///
  /// In es, this message translates to:
  /// **'Descuentos aplicados'**
  String get reportsTotalDiscounts;

  /// No description provided for @reportsDiscountLog.
  ///
  /// In es, this message translates to:
  /// **'Detalle de descuentos'**
  String get reportsDiscountLog;

  /// No description provided for @reportsDiscountBy.
  ///
  /// In es, this message translates to:
  /// **'por {admin}'**
  String reportsDiscountBy(String admin);

  /// No description provided for @reportsDiscountedSessions.
  ///
  /// In es, this message translates to:
  /// **'{count} salidas con descuento'**
  String reportsDiscountedSessions(int count);

  /// No description provided for @reportsRevenueByCategory.
  ///
  /// In es, this message translates to:
  /// **'Ingresos por categoría'**
  String get reportsRevenueByCategory;

  /// No description provided for @reportsWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp'**
  String get reportsWhatsapp;

  /// No description provided for @reportsWhatsappSent.
  ///
  /// In es, this message translates to:
  /// **'Enviados'**
  String get reportsWhatsappSent;

  /// No description provided for @reportsWhatsappFailed.
  ///
  /// In es, this message translates to:
  /// **'Fallidos'**
  String get reportsWhatsappFailed;

  /// No description provided for @reportsWhatsappPending.
  ///
  /// In es, this message translates to:
  /// **'En cola'**
  String get reportsWhatsappPending;

  /// No description provided for @reportsWhatsappDay.
  ///
  /// In es, this message translates to:
  /// **'{sent} enviados · {failed} fallidos'**
  String reportsWhatsappDay(int sent, int failed);

  /// No description provided for @reportsOccupancy.
  ///
  /// In es, this message translates to:
  /// **'Ocupación'**
  String get reportsOccupancy;

  /// No description provided for @reportsOpenSessions.
  ///
  /// In es, this message translates to:
  /// **'Vehículos dentro: {count}'**
  String reportsOpenSessions(int count);

  /// No description provided for @reportsNoCategoryData.
  ///
  /// In es, this message translates to:
  /// **'Sin datos por categoría'**
  String get reportsNoCategoryData;

  /// No description provided for @reportsNoRevenue.
  ///
  /// In es, this message translates to:
  /// **'Sin ingresos en este rango'**
  String get reportsNoRevenue;

  /// No description provided for @errorTitle.
  ///
  /// In es, this message translates to:
  /// **'Algo salió mal'**
  String get errorTitle;

  /// No description provided for @actionClearFilters.
  ///
  /// In es, this message translates to:
  /// **'Limpiar filtros'**
  String get actionClearFilters;

  /// No description provided for @notificationsToday.
  ///
  /// In es, this message translates to:
  /// **'Hoy'**
  String get notificationsToday;

  /// No description provided for @notificationsYesterday.
  ///
  /// In es, this message translates to:
  /// **'Ayer'**
  String get notificationsYesterday;

  /// No description provided for @notificationsEarlier.
  ///
  /// In es, this message translates to:
  /// **'Anteriores'**
  String get notificationsEarlier;

  /// No description provided for @notificationsEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Bandeja vacía'**
  String get notificationsEmptyTitle;

  /// No description provided for @notificationsEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Los avisos de entradas, salidas, turnos y mensualidades aparecerán aquí.'**
  String get notificationsEmptyHint;

  /// No description provided for @notificationsOpenRecords.
  ///
  /// In es, this message translates to:
  /// **'Ver registros'**
  String get notificationsOpenRecords;

  /// No description provided for @notificationsUnreadOnly.
  ///
  /// In es, this message translates to:
  /// **'No leídas'**
  String get notificationsUnreadOnly;

  /// No description provided for @notificationsAll.
  ///
  /// In es, this message translates to:
  /// **'Todas'**
  String get notificationsAll;

  /// No description provided for @notificationsFilterLabel.
  ///
  /// In es, this message translates to:
  /// **'Filtrar notificaciones'**
  String get notificationsFilterLabel;

  /// No description provided for @auditActionInsert.
  ///
  /// In es, this message translates to:
  /// **'Crear'**
  String get auditActionInsert;

  /// No description provided for @auditActionUpdate.
  ///
  /// In es, this message translates to:
  /// **'Editar'**
  String get auditActionUpdate;

  /// No description provided for @auditActionDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar'**
  String get auditActionDelete;

  /// No description provided for @auditEmptyFiltered.
  ///
  /// In es, this message translates to:
  /// **'Ningún cambio coincide con los filtros'**
  String get auditEmptyFiltered;

  /// No description provided for @usersSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Buscar por nombre o usuario'**
  String get usersSearchHint;

  /// No description provided for @usersEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin usuarios'**
  String get usersEmptyTitle;

  /// No description provided for @usersEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Agrega el primer operador para empezar a registrar movimientos.'**
  String get usersEmptyHint;

  /// No description provided for @usersAddFirst.
  ///
  /// In es, this message translates to:
  /// **'Agregar usuario'**
  String get usersAddFirst;

  /// No description provided for @recordsSummarySessions.
  ///
  /// In es, this message translates to:
  /// **'Sesiones'**
  String get recordsSummarySessions;

  /// No description provided for @recordsSummaryCharged.
  ///
  /// In es, this message translates to:
  /// **'Cobrado'**
  String get recordsSummaryCharged;

  /// No description provided for @recordsEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin movimientos'**
  String get recordsEmptyTitle;

  /// No description provided for @homeQuickActions.
  ///
  /// In es, this message translates to:
  /// **'Accesos rápidos'**
  String get homeQuickActions;

  /// No description provided for @homeSummaryHint.
  ///
  /// In es, this message translates to:
  /// **'Estado del parqueadero en tiempo real'**
  String get homeSummaryHint;

  /// No description provided for @shiftSummaryTitle.
  ///
  /// In es, this message translates to:
  /// **'Resumen del turno'**
  String get shiftSummaryTitle;

  /// No description provided for @spotsLegend.
  ///
  /// In es, this message translates to:
  /// **'Convenciones'**
  String get spotsLegend;

  /// No description provided for @spotsLegendFree.
  ///
  /// In es, this message translates to:
  /// **'Libre'**
  String get spotsLegendFree;

  /// No description provided for @spotsLegendOccupied.
  ///
  /// In es, this message translates to:
  /// **'Ocupado'**
  String get spotsLegendOccupied;

  /// No description provided for @spotsLegendHold.
  ///
  /// In es, this message translates to:
  /// **'Reserva'**
  String get spotsLegendHold;

  /// No description provided for @spotsLegendMaintenance.
  ///
  /// In es, this message translates to:
  /// **'Mantenimiento'**
  String get spotsLegendMaintenance;

  /// No description provided for @diagnosticsSummary.
  ///
  /// In es, this message translates to:
  /// **'Resumen operativo'**
  String get diagnosticsSummary;

  /// No description provided for @notificationsUnreadEmpty.
  ///
  /// In es, this message translates to:
  /// **'No tienes notificaciones sin leer'**
  String get notificationsUnreadEmpty;

  /// No description provided for @auditCount.
  ///
  /// In es, this message translates to:
  /// **'{count} cambios'**
  String auditCount(int count);

  /// No description provided for @auditEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Los cambios en datos maestros se registran automáticamente.'**
  String get auditEmptyHint;

  /// No description provided for @auditEmptyFilteredHint.
  ///
  /// In es, this message translates to:
  /// **'Prueba con otro rango de fechas, tabla o actor.'**
  String get auditEmptyFilteredHint;

  /// No description provided for @auditBefore.
  ///
  /// In es, this message translates to:
  /// **'Antes'**
  String get auditBefore;

  /// No description provided for @auditAfter.
  ///
  /// In es, this message translates to:
  /// **'Después'**
  String get auditAfter;

  /// No description provided for @auditField.
  ///
  /// In es, this message translates to:
  /// **'Campo'**
  String get auditField;

  /// No description provided for @usersSearchLabel.
  ///
  /// In es, this message translates to:
  /// **'Buscar usuario'**
  String get usersSearchLabel;

  /// No description provided for @loginOperatorAccess.
  ///
  /// In es, this message translates to:
  /// **'Acceso de operador'**
  String get loginOperatorAccess;

  /// No description provided for @loginHelper.
  ///
  /// In es, this message translates to:
  /// **'Usa el usuario y el PIN de 6 dígitos asignados por el administrador.'**
  String get loginHelper;

  /// No description provided for @loginSecure.
  ///
  /// In es, this message translates to:
  /// **'Conexión protegida'**
  String get loginSecure;

  /// No description provided for @loginShowPin.
  ///
  /// In es, this message translates to:
  /// **'Mostrar PIN'**
  String get loginShowPin;

  /// No description provided for @loginHidePin.
  ///
  /// In es, this message translates to:
  /// **'Ocultar PIN'**
  String get loginHidePin;

  /// No description provided for @loginFeatureCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Entradas y salidas en segundos'**
  String get loginFeatureCheckIn;

  /// No description provided for @loginFeatureCash.
  ///
  /// In es, this message translates to:
  /// **'Caja y turnos cuadrados'**
  String get loginFeatureCash;

  /// No description provided for @loginFeatureReports.
  ///
  /// In es, this message translates to:
  /// **'Reportes en tiempo real'**
  String get loginFeatureReports;

  /// No description provided for @reservationsActive.
  ///
  /// In es, this message translates to:
  /// **'Reservas activas'**
  String get reservationsActive;

  /// No description provided for @reservationsExpiring.
  ///
  /// In es, this message translates to:
  /// **'Por vencer'**
  String get reservationsExpiring;

  /// No description provided for @reservationsEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin reservas'**
  String get reservationsEmptyTitle;

  /// No description provided for @reservationsEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Reserva el cupo de un cliente para asegurar su entrada.'**
  String get reservationsEmptyHint;

  /// No description provided for @reservationsSearchLabel.
  ///
  /// In es, this message translates to:
  /// **'Buscar reserva'**
  String get reservationsSearchLabel;

  /// No description provided for @reservationsSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Placa, nombre, celular o código'**
  String get reservationsSearchHint;

  /// No description provided for @reservationWeb.
  ///
  /// In es, this message translates to:
  /// **'Web'**
  String get reservationWeb;

  /// No description provided for @reservationCall.
  ///
  /// In es, this message translates to:
  /// **'Llamar al cliente'**
  String get reservationCall;

  /// No description provided for @reservationWhatsApp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp al cliente'**
  String get reservationWhatsApp;

  /// No description provided for @reservationWhatsAppMessage.
  ///
  /// In es, this message translates to:
  /// **'Hola, te escribimos por tu reserva de la placa {plate}.'**
  String reservationWhatsAppMessage(String plate);

  /// No description provided for @reservationsOnlyExpiring.
  ///
  /// In es, this message translates to:
  /// **'Solo por vencer'**
  String get reservationsOnlyExpiring;

  /// No description provided for @reservationsOnlyPublic.
  ///
  /// In es, this message translates to:
  /// **'Solo web'**
  String get reservationsOnlyPublic;

  /// No description provided for @reservationsCopyCsv.
  ///
  /// In es, this message translates to:
  /// **'Copiar CSV'**
  String get reservationsCopyCsv;

  /// No description provided for @reservationsCsvCopied.
  ///
  /// In es, this message translates to:
  /// **'Reservas copiadas en CSV'**
  String get reservationsCsvCopied;

  /// No description provided for @reservationsCount.
  ///
  /// In es, this message translates to:
  /// **'{count} reservas'**
  String reservationsCount(int count);

  /// No description provided for @reservationsFilteredEmpty.
  ///
  /// In es, this message translates to:
  /// **'Ninguna reserva coincide con el filtro'**
  String get reservationsFilteredEmpty;

  /// No description provided for @monthlyPassesEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin mensualidades'**
  String get monthlyPassesEmptyTitle;

  /// No description provided for @monthlyPassesEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Crea una mensualidad para cobrar por adelantado y agilizar la salida.'**
  String get monthlyPassesEmptyHint;

  /// No description provided for @monthlyPassesActive.
  ///
  /// In es, this message translates to:
  /// **'Vigentes'**
  String get monthlyPassesActive;

  /// No description provided for @monthlyPassesCount.
  ///
  /// In es, this message translates to:
  /// **'{count} mensualidades'**
  String monthlyPassesCount(int count);

  /// No description provided for @monthlyPassesOnlyActive.
  ///
  /// In es, this message translates to:
  /// **'Solo vigentes'**
  String get monthlyPassesOnlyActive;

  /// No description provided for @monthlyPassesFilteredEmpty.
  ///
  /// In es, this message translates to:
  /// **'Ninguna mensualidad coincide con el filtro'**
  String get monthlyPassesFilteredEmpty;

  /// No description provided for @monthlyPassesList.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades registradas'**
  String get monthlyPassesList;

  /// No description provided for @categoriesEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Crea las categorías del parqueadero (moto, carro, camioneta…) para asignar tarifas y cupos.'**
  String get categoriesEmptyHint;

  /// No description provided for @tariffsEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Agrega tarifas por hora, día, noche o mensualidad para cada categoría.'**
  String get tariffsEmptyHint;

  /// No description provided for @diagnosticsPendingQueue.
  ///
  /// In es, this message translates to:
  /// **'Cola pendiente'**
  String get diagnosticsPendingQueue;

  /// No description provided for @diagnosticsAlerts.
  ///
  /// In es, this message translates to:
  /// **'Alertas'**
  String get diagnosticsAlerts;

  /// No description provided for @diagnosticsOpenNow.
  ///
  /// In es, this message translates to:
  /// **'Dentro ahora'**
  String get diagnosticsOpenNow;

  /// No description provided for @vehiclesCount.
  ///
  /// In es, this message translates to:
  /// **'{count} vehículos'**
  String vehiclesCount(int count);

  /// No description provided for @parkedCount.
  ///
  /// In es, this message translates to:
  /// **'{count} dentro'**
  String parkedCount(int count);

  /// No description provided for @checkOutEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Parqueadero vacío'**
  String get checkOutEmptyTitle;

  /// No description provided for @checkOutEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Registra una entrada para verla aquí y cobrarla al salir.'**
  String get checkOutEmptyHint;

  /// No description provided for @checkOutGoToCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Registrar entrada'**
  String get checkOutGoToCheckIn;

  /// No description provided for @checkInVehicleSection.
  ///
  /// In es, this message translates to:
  /// **'Vehículo'**
  String get checkInVehicleSection;

  /// No description provided for @checkInHoldLookup.
  ///
  /// In es, this message translates to:
  /// **'Buscar reserva ({count})'**
  String checkInHoldLookup(int count);

  /// No description provided for @checkInHoldLookupTitle.
  ///
  /// In es, this message translates to:
  /// **'Reservas activas'**
  String get checkInHoldLookupTitle;

  /// No description provided for @checkInHoldLookupEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay reservas activas en este momento.'**
  String get checkInHoldLookupEmpty;

  /// No description provided for @checkInVehicleHint.
  ///
  /// In es, this message translates to:
  /// **'Placa, categoría y datos del vehículo'**
  String get checkInVehicleHint;

  /// No description provided for @checkInEvidenceSection.
  ///
  /// In es, this message translates to:
  /// **'Evidencia'**
  String get checkInEvidenceSection;

  /// No description provided for @checkInEvidenceHint.
  ///
  /// In es, this message translates to:
  /// **'Fotos o video del estado del vehículo'**
  String get checkInEvidenceHint;

  /// No description provided for @notifTypeCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get notifTypeCheckIn;

  /// No description provided for @notifTypeCheckOut.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get notifTypeCheckOut;

  /// No description provided for @notifTypePassExpiring.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad por vencer'**
  String get notifTypePassExpiring;

  /// No description provided for @notifTypePassRenewed.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad renovada'**
  String get notifTypePassRenewed;

  /// No description provided for @notifTypeOverstay.
  ///
  /// In es, this message translates to:
  /// **'Estadía larga'**
  String get notifTypeOverstay;

  /// No description provided for @notifTypeReservation.
  ///
  /// In es, this message translates to:
  /// **'Reserva web'**
  String get notifTypeReservation;

  /// No description provided for @notifTypeShiftClosed.
  ///
  /// In es, this message translates to:
  /// **'Cierre de turno'**
  String get notifTypeShiftClosed;

  /// No description provided for @notifTypeGeneric.
  ///
  /// In es, this message translates to:
  /// **'Aviso'**
  String get notifTypeGeneric;

  /// No description provided for @aboutDeveloper.
  ///
  /// In es, this message translates to:
  /// **'Acerca del desarrollador'**
  String get aboutDeveloper;

  /// No description provided for @aboutRole.
  ///
  /// In es, this message translates to:
  /// **'Ingeniero de Sistemas'**
  String get aboutRole;

  /// No description provided for @aboutIntro.
  ///
  /// In es, this message translates to:
  /// **'Ingeniero de Sistemas con más de 7 años de experiencia en desarrollo web y móvil. Diseño y construyo la app, el backend, la base de datos y la infraestructura, cuidando la experiencia de uso y los detalles.'**
  String get aboutIntro;

  /// No description provided for @aboutFindMe.
  ///
  /// In es, this message translates to:
  /// **'Encuéntrame'**
  String get aboutFindMe;

  /// No description provided for @aboutWebsite.
  ///
  /// In es, this message translates to:
  /// **'Sitio web'**
  String get aboutWebsite;

  /// No description provided for @aboutGitHub.
  ///
  /// In es, this message translates to:
  /// **'GitHub'**
  String get aboutGitHub;

  /// No description provided for @aboutLinkedIn.
  ///
  /// In es, this message translates to:
  /// **'LinkedIn'**
  String get aboutLinkedIn;

  /// No description provided for @aboutInstagram.
  ///
  /// In es, this message translates to:
  /// **'Instagram'**
  String get aboutInstagram;

  /// No description provided for @aboutAppTitle.
  ///
  /// In es, this message translates to:
  /// **'Sobre la app'**
  String get aboutAppTitle;

  /// No description provided for @aboutAppBody.
  ///
  /// In es, this message translates to:
  /// **'Sistema de gestión de parqueadero: entradas y salidas, cobro por tiempo, turnos de caja, mensualidades, reservas y reportes en tiempo real.'**
  String get aboutAppBody;

  /// No description provided for @aboutVersion.
  ///
  /// In es, this message translates to:
  /// **'Versión {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutMadeBy.
  ///
  /// In es, this message translates to:
  /// **'Hecho por DevPaul'**
  String get aboutMadeBy;

  /// No description provided for @aboutRights.
  ///
  /// In es, this message translates to:
  /// **'© 2026 DevPaul. Todos los derechos reservados.'**
  String get aboutRights;

  /// No description provided for @aboutLogoLabel.
  ///
  /// In es, this message translates to:
  /// **'Logotipo de DevPaul'**
  String get aboutLogoLabel;

  /// No description provided for @aboutOpenError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir el enlace'**
  String get aboutOpenError;

  /// No description provided for @shiftOpeningHint.
  ///
  /// In es, this message translates to:
  /// **'Cuenta el efectivo con el que inicia la caja.'**
  String get shiftOpeningHint;

  /// No description provided for @shiftClosedHint.
  ///
  /// In es, this message translates to:
  /// **'Resumen del último turno cerrado.'**
  String get shiftClosedHint;

  /// No description provided for @diagnosticsHealthyTitle.
  ///
  /// In es, this message translates to:
  /// **'Todo en orden'**
  String get diagnosticsHealthyTitle;

  /// No description provided for @diagnosticsHealthyHint.
  ///
  /// In es, this message translates to:
  /// **'No hay alertas ni colas pendientes en este momento.'**
  String get diagnosticsHealthyHint;

  /// No description provided for @diagnosticsAttention.
  ///
  /// In es, this message translates to:
  /// **'{count} punto(s) requieren atención'**
  String diagnosticsAttention(int count);

  /// No description provided for @diagnosticsAttentionHint.
  ///
  /// In es, this message translates to:
  /// **'Revisa las secciones marcadas abajo.'**
  String get diagnosticsAttentionHint;

  /// No description provided for @routeErrorTitle.
  ///
  /// In es, this message translates to:
  /// **'Página no encontrada'**
  String get routeErrorTitle;

  /// No description provided for @routeErrorBody.
  ///
  /// In es, this message translates to:
  /// **'La ruta no existe o ya no está disponible. Vuelve al inicio para continuar.'**
  String get routeErrorBody;

  /// No description provided for @routeErrorHome.
  ///
  /// In es, this message translates to:
  /// **'Volver al inicio'**
  String get routeErrorHome;

  /// No description provided for @loginSessionExpired.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión expiró. Ingresa de nuevo para continuar.'**
  String get loginSessionExpired;

  /// No description provided for @checkoutChargeAmount.
  ///
  /// In es, this message translates to:
  /// **'Cobrar {amount}'**
  String checkoutChargeAmount(String amount);

  /// No description provided for @checkoutCashExact.
  ///
  /// In es, this message translates to:
  /// **'Exacto'**
  String get checkoutCashExact;

  /// No description provided for @cashCountQuantity.
  ///
  /// In es, this message translates to:
  /// **'Cantidad de {denomination}'**
  String cashCountQuantity(String denomination);

  /// No description provided for @plateScanAction.
  ///
  /// In es, this message translates to:
  /// **'Escanear placa'**
  String get plateScanAction;

  /// No description provided for @vehicleEditTitle.
  ///
  /// In es, this message translates to:
  /// **'Editar vehículo'**
  String get vehicleEditTitle;

  /// No description provided for @vehicleEditTooltip.
  ///
  /// In es, this message translates to:
  /// **'Editar vehículo {plate}'**
  String vehicleEditTooltip(String plate);

  /// No description provided for @vehicleUpdated.
  ///
  /// In es, this message translates to:
  /// **'Vehículo {plate} actualizado'**
  String vehicleUpdated(String plate);

  /// No description provided for @vehicleEditHint.
  ///
  /// In es, this message translates to:
  /// **'La placa no cambia; puedes ajustar categoría, marca y color.'**
  String get vehicleEditHint;

  /// No description provided for @autoLockTitle.
  ///
  /// In es, this message translates to:
  /// **'Bloqueo automático'**
  String get autoLockTitle;

  /// No description provided for @autoLockHint.
  ///
  /// In es, this message translates to:
  /// **'Bloquea la app tras este tiempo sin uso y pide el PIN para volver.'**
  String get autoLockHint;

  /// No description provided for @autoLockOff.
  ///
  /// In es, this message translates to:
  /// **'Desactivado'**
  String get autoLockOff;

  /// No description provided for @autoLockMinutes.
  ///
  /// In es, this message translates to:
  /// **'{count} min'**
  String autoLockMinutes(int count);

  /// No description provided for @lockTitle.
  ///
  /// In es, this message translates to:
  /// **'Sesión bloqueada'**
  String get lockTitle;

  /// No description provided for @lockHint.
  ///
  /// In es, this message translates to:
  /// **'Ingresa tu PIN para continuar.'**
  String get lockHint;

  /// No description provided for @lockUnlock.
  ///
  /// In es, this message translates to:
  /// **'Desbloquear'**
  String get lockUnlock;

  /// No description provided for @lockWrongPin.
  ///
  /// In es, this message translates to:
  /// **'PIN incorrecto. Inténtalo de nuevo.'**
  String get lockWrongPin;

  /// No description provided for @lockAttemptsLeft.
  ///
  /// In es, this message translates to:
  /// **'Intentos restantes: {count}'**
  String lockAttemptsLeft(int count);

  /// No description provided for @lockLogout.
  ///
  /// In es, this message translates to:
  /// **'Cerrar sesión'**
  String get lockLogout;

  /// No description provided for @settingsMinVersion.
  ///
  /// In es, this message translates to:
  /// **'Versión mínima de la app'**
  String get settingsMinVersion;

  /// No description provided for @settingsMinVersionHint.
  ///
  /// In es, this message translates to:
  /// **'Opcional, ej. 1.4.2. Los APK más antiguos verán un aviso de actualización.'**
  String get settingsMinVersionHint;

  /// No description provided for @settingsMinVersionInvalid.
  ///
  /// In es, this message translates to:
  /// **'Usa el formato 1.4.2'**
  String get settingsMinVersionInvalid;

  /// No description provided for @updateRequired.
  ///
  /// In es, this message translates to:
  /// **'Actualiza la app: este equipo tiene {current} y la sede requiere {minimum} o superior.'**
  String updateRequired(String current, String minimum);

  /// No description provided for @helpTitle.
  ///
  /// In es, this message translates to:
  /// **'Ayuda'**
  String get helpTitle;

  /// No description provided for @helpIntro.
  ///
  /// In es, this message translates to:
  /// **'Guías rápidas para la operación diaria.'**
  String get helpIntro;

  /// No description provided for @helpSearchLabel.
  ///
  /// In es, this message translates to:
  /// **'Buscar en la ayuda'**
  String get helpSearchLabel;

  /// No description provided for @helpResults.
  ///
  /// In es, this message translates to:
  /// **'{count} artículos'**
  String helpResults(int count);

  /// No description provided for @helpNoResults.
  ///
  /// In es, this message translates to:
  /// **'No hay artículos que coincidan con la búsqueda.'**
  String get helpNoResults;

  /// No description provided for @helpSectionStart.
  ///
  /// In es, this message translates to:
  /// **'Primeros pasos'**
  String get helpSectionStart;

  /// No description provided for @helpSectionCash.
  ///
  /// In es, this message translates to:
  /// **'Cobros y caja'**
  String get helpSectionCash;

  /// No description provided for @helpSectionVehicles.
  ///
  /// In es, this message translates to:
  /// **'Vehículos'**
  String get helpSectionVehicles;

  /// No description provided for @helpSectionOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión y seguridad'**
  String get helpSectionOffline;

  /// No description provided for @helpOpenShiftTitle.
  ///
  /// In es, this message translates to:
  /// **'Abrir turno'**
  String get helpOpenShiftTitle;

  /// No description provided for @helpOpenShiftBody.
  ///
  /// In es, this message translates to:
  /// **'Entra en Caja y pulsa Abrir turno. Cuenta el efectivo inicial; ese valor será la base del arqueo.'**
  String get helpOpenShiftBody;

  /// No description provided for @helpChargeTitle.
  ///
  /// In es, this message translates to:
  /// **'Cobrar una salida'**
  String get helpChargeTitle;

  /// No description provided for @helpChargeBody.
  ///
  /// In es, this message translates to:
  /// **'En Salida busca la placa o escanea el QR, revisa el desglose y pulsa Cobrar. Elige el método de pago y confirma.'**
  String get helpChargeBody;

  /// No description provided for @helpReprintTitle.
  ///
  /// In es, this message translates to:
  /// **'Reimprimir un ticket'**
  String get helpReprintTitle;

  /// No description provided for @helpReprintBody.
  ///
  /// In es, this message translates to:
  /// **'Abre el historial del vehículo o la sesión abierta y usa Reimprimir ticket para generar el recibo de nuevo.'**
  String get helpReprintBody;

  /// No description provided for @helpCloseShiftTitle.
  ///
  /// In es, this message translates to:
  /// **'Cerrar el turno (arqueo)'**
  String get helpCloseShiftTitle;

  /// No description provided for @helpCloseShiftBody.
  ///
  /// In es, this message translates to:
  /// **'En Caja pulsa Cerrar turno, cuenta el efectivo (puedes usar el contador por denominaciones) y confirma la diferencia si existe.'**
  String get helpCloseShiftBody;

  /// No description provided for @helpMovementTitle.
  ///
  /// In es, this message translates to:
  /// **'Ingresos y retiros de efectivo'**
  String get helpMovementTitle;

  /// No description provided for @helpMovementBody.
  ///
  /// In es, this message translates to:
  /// **'Desde Caja registra un retiro o ingreso con su motivo. Queda en el historial del turno y en los reportes.'**
  String get helpMovementBody;

  /// No description provided for @helpCheckInTitle.
  ///
  /// In es, this message translates to:
  /// **'Registrar una entrada'**
  String get helpCheckInTitle;

  /// No description provided for @helpCheckInBody.
  ///
  /// In es, this message translates to:
  /// **'En Entrada escribe la placa, elige categoría y espacio si aplica, y adjunta fotos o video del estado del vehículo.'**
  String get helpCheckInBody;

  /// No description provided for @helpReservationTitle.
  ///
  /// In es, this message translates to:
  /// **'Reservas de cupo'**
  String get helpReservationTitle;

  /// No description provided for @helpReservationBody.
  ///
  /// In es, this message translates to:
  /// **'En Reservas crea una con placa, categoría y hora límite. Desde la reserva puedes registrar la entrada o cancelarla.'**
  String get helpReservationBody;

  /// No description provided for @helpPassTitle.
  ///
  /// In es, this message translates to:
  /// **'Mensualidades'**
  String get helpPassTitle;

  /// No description provided for @helpPassBody.
  ///
  /// In es, this message translates to:
  /// **'En Mensualidades agrega el vehículo, el periodo y el valor. Puedes cobrar renovaciones y avisar por WhatsApp.'**
  String get helpPassBody;

  /// No description provided for @helpOfflineTitle.
  ///
  /// In es, this message translates to:
  /// **'Trabajar sin conexión'**
  String get helpOfflineTitle;

  /// No description provided for @helpOfflineBody.
  ///
  /// In es, this message translates to:
  /// **'Entradas, salidas y cambios de vehículos se guardan y sincronizan al volver la red. Las acciones de caja y mensualidades requieren conexión.'**
  String get helpOfflineBody;

  /// No description provided for @helpAutoLockTitle.
  ///
  /// In es, this message translates to:
  /// **'Bloqueo automático'**
  String get helpAutoLockTitle;

  /// No description provided for @helpAutoLockBody.
  ///
  /// In es, this message translates to:
  /// **'Si la app queda inactiva pide el PIN. Cambia el tiempo en Menú → Bloqueo automático (o en el sidebar).'**
  String get helpAutoLockBody;

  /// No description provided for @helpUpdateTitle.
  ///
  /// In es, this message translates to:
  /// **'Aviso de actualización'**
  String get helpUpdateTitle;

  /// No description provided for @helpUpdateBody.
  ///
  /// In es, this message translates to:
  /// **'Si aparece un aviso de versión, instala el APK más reciente que te entregue el administrador; la app seguirá funcionando para lo básico hasta entonces.'**
  String get helpUpdateBody;

  /// No description provided for @diagnosticsClientNetwork.
  ///
  /// In es, this message translates to:
  /// **'Red del cliente'**
  String get diagnosticsClientNetwork;

  /// No description provided for @diagnosticsTimeouts.
  ///
  /// In es, this message translates to:
  /// **'Tiempos de espera agotados'**
  String get diagnosticsTimeouts;

  /// No description provided for @diagnosticsRetries.
  ///
  /// In es, this message translates to:
  /// **'Reintentos automáticos'**
  String get diagnosticsRetries;

  /// No description provided for @diagnosticsFailedRequests.
  ///
  /// In es, this message translates to:
  /// **'Solicitudes fallidas'**
  String get diagnosticsFailedRequests;

  /// No description provided for @evidenceDuration.
  ///
  /// In es, this message translates to:
  /// **'Tiempo en el parqueadero'**
  String get evidenceDuration;

  /// No description provided for @evidenceEstimatedAmount.
  ///
  /// In es, this message translates to:
  /// **'Valor estimado'**
  String get evidenceEstimatedAmount;

  /// No description provided for @evidenceChargedAmount.
  ///
  /// In es, this message translates to:
  /// **'Total cobrado'**
  String get evidenceChargedAmount;

  /// No description provided for @evidencePassCovered.
  ///
  /// In es, this message translates to:
  /// **'Cubierto por mensualidad'**
  String get evidencePassCovered;

  /// No description provided for @evidencePriceMayChange.
  ///
  /// In es, this message translates to:
  /// **'Puede cambiar hasta la salida'**
  String get evidencePriceMayChange;

  /// No description provided for @evidenceCall.
  ///
  /// In es, this message translates to:
  /// **'Llamar al parqueadero'**
  String get evidenceCall;

  /// No description provided for @evidenceWhatsApp.
  ///
  /// In es, this message translates to:
  /// **'Escribir por WhatsApp'**
  String get evidenceWhatsApp;

  /// No description provided for @evidenceWhatsAppMessage.
  ///
  /// In es, this message translates to:
  /// **'Hola, escribo por el vehículo {plate}.'**
  String evidenceWhatsAppMessage(String plate);

  /// No description provided for @preferencesTitle.
  ///
  /// In es, this message translates to:
  /// **'Ajustes'**
  String get preferencesTitle;

  /// No description provided for @preferencesHint.
  ///
  /// In es, this message translates to:
  /// **'Idioma, apariencia y bloqueo automático.'**
  String get preferencesHint;

  /// No description provided for @aboutTitle.
  ///
  /// In es, this message translates to:
  /// **'Acerca de'**
  String get aboutTitle;

  /// No description provided for @aboutDevelopers.
  ///
  /// In es, this message translates to:
  /// **'Desarrolladores'**
  String get aboutDevelopers;

  /// No description provided for @aboutJimmyRole.
  ///
  /// In es, this message translates to:
  /// **'Desarrollador'**
  String get aboutJimmyRole;

  /// No description provided for @monthlyPassUseTariff.
  ///
  /// In es, this message translates to:
  /// **'Usar tarifa mensual ({amount})'**
  String monthlyPassUseTariff(String amount);

  /// No description provided for @emergencyTitle.
  ///
  /// In es, this message translates to:
  /// **'Emergencia'**
  String get emergencyTitle;

  /// No description provided for @emergencyBody.
  ///
  /// In es, this message translates to:
  /// **'Reporta la emergencia al cuadrante de policía más cercano.'**
  String get emergencyBody;

  /// No description provided for @emergencyDrawerHint.
  ///
  /// In es, this message translates to:
  /// **'Llamar al cuadrante de policía'**
  String get emergencyDrawerHint;

  /// No description provided for @emergencyNumberLabel.
  ///
  /// In es, this message translates to:
  /// **'Cuadrante de policía más cercano'**
  String get emergencyNumberLabel;

  /// No description provided for @emergencyDefaultLabel.
  ///
  /// In es, this message translates to:
  /// **'Línea de emergencia'**
  String get emergencyDefaultLabel;

  /// No description provided for @emergencyDefaultHint.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay un número del cuadrante configurado.'**
  String get emergencyDefaultHint;

  /// No description provided for @emergencyCallNow.
  ///
  /// In es, this message translates to:
  /// **'Llamar ahora'**
  String get emergencyCallNow;

  /// No description provided for @emergencyCallDefault.
  ///
  /// In es, this message translates to:
  /// **'Llamar al {phone}'**
  String emergencyCallDefault(String phone);

  /// No description provided for @emergencyGoToSettings.
  ///
  /// In es, this message translates to:
  /// **'Configurar en Ajustes'**
  String get emergencyGoToSettings;

  /// No description provided for @emergencyAskAdmin.
  ///
  /// In es, this message translates to:
  /// **'Pide al administrador que configure el número del cuadrante en Ajustes.'**
  String get emergencyAskAdmin;

  /// No description provided for @emergencyCallFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir el marcador.'**
  String get emergencyCallFailed;

  /// No description provided for @emergencyLocation.
  ///
  /// In es, this message translates to:
  /// **'Ubicación: {location}'**
  String emergencyLocation(String location);

  /// No description provided for @reportsPeriodTitle.
  ///
  /// In es, this message translates to:
  /// **'Comparación por periodo'**
  String get reportsPeriodTitle;

  /// No description provided for @reportsPeriodSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Cada mes frente al mes anterior y al mismo mes del año pasado'**
  String get reportsPeriodSubtitle;

  /// No description provided for @reportsPeriodActiveLotOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo la sede activa'**
  String get reportsPeriodActiveLotOnly;

  /// No description provided for @reportsPeriodMonths.
  ///
  /// In es, this message translates to:
  /// **'{count} meses'**
  String reportsPeriodMonths(int count);

  /// No description provided for @reportsPeriodMetricLabel.
  ///
  /// In es, this message translates to:
  /// **'Indicador'**
  String get reportsPeriodMetricLabel;

  /// No description provided for @reportsPeriodMetricRevenue.
  ///
  /// In es, this message translates to:
  /// **'Ingresos'**
  String get reportsPeriodMetricRevenue;

  /// No description provided for @reportsPeriodMetricEntries.
  ///
  /// In es, this message translates to:
  /// **'Entradas'**
  String get reportsPeriodMetricEntries;

  /// No description provided for @reportsPeriodMetricExits.
  ///
  /// In es, this message translates to:
  /// **'Salidas'**
  String get reportsPeriodMetricExits;

  /// No description provided for @reportsPeriodMetricAvgTicket.
  ///
  /// In es, this message translates to:
  /// **'Ticket promedio'**
  String get reportsPeriodMetricAvgTicket;

  /// No description provided for @reportsPeriodMetricAvgStay.
  ///
  /// In es, this message translates to:
  /// **'Estadía promedio'**
  String get reportsPeriodMetricAvgStay;

  /// No description provided for @reportsPeriodMetricPassRevenue.
  ///
  /// In es, this message translates to:
  /// **'Ingresos por mensualidades'**
  String get reportsPeriodMetricPassRevenue;

  /// No description provided for @reportsPeriodMetricReservations.
  ///
  /// In es, this message translates to:
  /// **'Reservas'**
  String get reportsPeriodMetricReservations;

  /// No description provided for @reportsPeriodReservationsUsed.
  ///
  /// In es, this message translates to:
  /// **'{count} usadas'**
  String reportsPeriodReservationsUsed(int count);

  /// No description provided for @reportsPeriodPartial.
  ///
  /// In es, this message translates to:
  /// **'Mes en curso · {days} de {total} días'**
  String reportsPeriodPartial(int days, int total);

  /// No description provided for @reportsPeriodPartialChip.
  ///
  /// In es, this message translates to:
  /// **'Parcial'**
  String get reportsPeriodPartialChip;

  /// No description provided for @reportsPeriodPartialHint.
  ///
  /// In es, this message translates to:
  /// **'Se compara con los primeros {days} días de cada mes'**
  String reportsPeriodPartialHint(int days);

  /// No description provided for @reportsPeriodVsMonth.
  ///
  /// In es, this message translates to:
  /// **'{delta} vs mes anterior'**
  String reportsPeriodVsMonth(String delta);

  /// No description provided for @reportsPeriodVsYear.
  ///
  /// In es, this message translates to:
  /// **'{delta} vs año anterior'**
  String reportsPeriodVsYear(String delta);

  /// No description provided for @reportsPeriodFlatMonth.
  ///
  /// In es, this message translates to:
  /// **'Igual que el mes anterior'**
  String get reportsPeriodFlatMonth;

  /// No description provided for @reportsPeriodFlatYear.
  ///
  /// In es, this message translates to:
  /// **'Igual que el año anterior'**
  String get reportsPeriodFlatYear;

  /// No description provided for @reportsPeriodNoBase.
  ///
  /// In es, this message translates to:
  /// **'Sin base de comparación'**
  String get reportsPeriodNoBase;

  /// No description provided for @reportsPeriodLegendCurrent.
  ///
  /// In es, this message translates to:
  /// **'Mes'**
  String get reportsPeriodLegendCurrent;

  /// No description provided for @reportsPeriodLegendLastYear.
  ///
  /// In es, this message translates to:
  /// **'Mismo mes del año anterior'**
  String get reportsPeriodLegendLastYear;

  /// No description provided for @reportsPeriodEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay historial'**
  String get reportsPeriodEmptyTitle;

  /// No description provided for @reportsPeriodEmpty.
  ///
  /// In es, this message translates to:
  /// **'Cuando el parqueadero tenga movimiento verás aquí la comparación mensual.'**
  String get reportsPeriodEmpty;

  /// No description provided for @reportsPeriodUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo cargar la comparación.'**
  String get reportsPeriodUnavailable;

  /// No description provided for @reportsPeriodBarSemantics.
  ///
  /// In es, this message translates to:
  /// **'{month}: {value}; año anterior: {previous}'**
  String reportsPeriodBarSemantics(String month, String value, String previous);

  /// No description provided for @reportsPeriodPdfPartial.
  ///
  /// In es, this message translates to:
  /// **'{month} ({days})'**
  String reportsPeriodPdfPartial(String month, String days);

  /// No description provided for @reportsPeriodPdfNoBase.
  ///
  /// In es, this message translates to:
  /// **'n/d'**
  String get reportsPeriodPdfNoBase;

  /// No description provided for @navSatisfaction.
  ///
  /// In es, this message translates to:
  /// **'Satisfacción'**
  String get navSatisfaction;

  /// No description provided for @feedbackTitle.
  ///
  /// In es, this message translates to:
  /// **'Tu opinión'**
  String get feedbackTitle;

  /// No description provided for @feedbackGateTitle.
  ///
  /// In es, this message translates to:
  /// **'Ingresa la placa para calificar tu visita'**
  String get feedbackGateTitle;

  /// No description provided for @feedbackGateHint.
  ///
  /// In es, this message translates to:
  /// **'La placa impresa en el recibo es la clave de acceso.'**
  String get feedbackGateHint;

  /// No description provided for @feedbackUnlock.
  ///
  /// In es, this message translates to:
  /// **'Continuar'**
  String get feedbackUnlock;

  /// No description provided for @feedbackHeroTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cómo fue tu visita a {lot}?'**
  String feedbackHeroTitle(String lot);

  /// No description provided for @feedbackHeroSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Tu opinión ayuda a mejorar el servicio. Toma menos de un minuto.'**
  String get feedbackHeroSubtitle;

  /// No description provided for @feedbackRateLabel.
  ///
  /// In es, this message translates to:
  /// **'Tu calificación'**
  String get feedbackRateLabel;

  /// No description provided for @feedbackStarLabel.
  ///
  /// In es, this message translates to:
  /// **'Calificar con {rating} estrellas'**
  String feedbackStarLabel(int rating);

  /// No description provided for @feedbackRating1.
  ///
  /// In es, this message translates to:
  /// **'Muy mala'**
  String get feedbackRating1;

  /// No description provided for @feedbackRating2.
  ///
  /// In es, this message translates to:
  /// **'Mala'**
  String get feedbackRating2;

  /// No description provided for @feedbackRating3.
  ///
  /// In es, this message translates to:
  /// **'Regular'**
  String get feedbackRating3;

  /// No description provided for @feedbackRating4.
  ///
  /// In es, this message translates to:
  /// **'Buena'**
  String get feedbackRating4;

  /// No description provided for @feedbackRating5.
  ///
  /// In es, this message translates to:
  /// **'Excelente'**
  String get feedbackRating5;

  /// No description provided for @feedbackCommentLabel.
  ///
  /// In es, this message translates to:
  /// **'Comentario (opcional)'**
  String get feedbackCommentLabel;

  /// No description provided for @feedbackCommentHint.
  ///
  /// In es, this message translates to:
  /// **'Cuéntanos qué podemos mejorar'**
  String get feedbackCommentHint;

  /// No description provided for @feedbackSubmit.
  ///
  /// In es, this message translates to:
  /// **'Enviar calificación'**
  String get feedbackSubmit;

  /// No description provided for @feedbackThanksTitle.
  ///
  /// In es, this message translates to:
  /// **'¡Gracias por tu opinión!'**
  String get feedbackThanksTitle;

  /// No description provided for @feedbackThanksBody.
  ///
  /// In es, this message translates to:
  /// **'Tu calificación ayuda a que el servicio mejore cada día.'**
  String get feedbackThanksBody;

  /// No description provided for @feedbackCloseHint.
  ///
  /// In es, this message translates to:
  /// **'Puedes cerrar esta página.'**
  String get feedbackCloseHint;

  /// No description provided for @feedbackAlreadyTitle.
  ///
  /// In es, this message translates to:
  /// **'Ya calificaste esta visita'**
  String get feedbackAlreadyTitle;

  /// No description provided for @feedbackAlreadyBody.
  ///
  /// In es, this message translates to:
  /// **'Gracias. Solo se acepta una calificación por visita.'**
  String get feedbackAlreadyBody;

  /// No description provided for @feedbackInvalidTitle.
  ///
  /// In es, this message translates to:
  /// **'No encontramos esta visita'**
  String get feedbackInvalidTitle;

  /// No description provided for @feedbackInvalidBody.
  ///
  /// In es, this message translates to:
  /// **'Revisa el enlace o el código del recibo. Si el problema continúa, pide ayuda en la recepción.'**
  String get feedbackInvalidBody;

  /// No description provided for @feedbackPendingTitle.
  ///
  /// In es, this message translates to:
  /// **'Tu visita sigue en curso'**
  String get feedbackPendingTitle;

  /// No description provided for @feedbackPendingBody.
  ///
  /// In es, this message translates to:
  /// **'Podrás calificarla cuando registres la salida.'**
  String get feedbackPendingBody;

  /// No description provided for @feedbackReportTitle.
  ///
  /// In es, this message translates to:
  /// **'Satisfacción del cliente'**
  String get feedbackReportTitle;

  /// No description provided for @feedbackReportSubtitle.
  ///
  /// In es, this message translates to:
  /// **'Opiniones de tus clientes en el periodo'**
  String get feedbackReportSubtitle;

  /// No description provided for @feedbackPeriodSummary.
  ///
  /// In es, this message translates to:
  /// **'{total, plural, =1{1 respuesta} other{{total} respuestas}} · últimos {days} días'**
  String feedbackPeriodSummary(int total, int days);

  /// No description provided for @feedbackAverage.
  ///
  /// In es, this message translates to:
  /// **'Calificación promedio'**
  String get feedbackAverage;

  /// No description provided for @feedbackAverageValue.
  ///
  /// In es, this message translates to:
  /// **'{whole},{decimal}'**
  String feedbackAverageValue(int whole, int decimal);

  /// No description provided for @feedbackAverageCaption.
  ///
  /// In es, this message translates to:
  /// **'{total, plural, =0{Sin respuestas} =1{Basada en 1 respuesta} other{Basada en {total} respuestas}}'**
  String feedbackAverageCaption(int total);

  /// No description provided for @feedbackResponses.
  ///
  /// In es, this message translates to:
  /// **'Respuestas'**
  String get feedbackResponses;

  /// No description provided for @feedbackResponseRate.
  ///
  /// In es, this message translates to:
  /// **'{percent}% de las salidas'**
  String feedbackResponseRate(int percent);

  /// No description provided for @feedbackLowRatings.
  ///
  /// In es, this message translates to:
  /// **'Calificaciones bajas'**
  String get feedbackLowRatings;

  /// No description provided for @feedbackLowCaption.
  ///
  /// In es, this message translates to:
  /// **'1 a 3 estrellas'**
  String get feedbackLowCaption;

  /// No description provided for @feedbackLowEmpty.
  ///
  /// In es, this message translates to:
  /// **'Ninguna'**
  String get feedbackLowEmpty;

  /// No description provided for @feedbackDistribution.
  ///
  /// In es, this message translates to:
  /// **'Distribución'**
  String get feedbackDistribution;

  /// No description provided for @feedbackDistributionRow.
  ///
  /// In es, this message translates to:
  /// **'{rating} estrellas'**
  String feedbackDistributionRow(int rating);

  /// No description provided for @feedbackDistributionSemantics.
  ///
  /// In es, this message translates to:
  /// **'{rating} estrellas: {count} respuestas'**
  String feedbackDistributionSemantics(int rating, int count);

  /// No description provided for @feedbackRecent.
  ///
  /// In es, this message translates to:
  /// **'Últimos comentarios'**
  String get feedbackRecent;

  /// No description provided for @feedbackRecentEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin comentarios en el periodo'**
  String get feedbackRecentEmpty;

  /// No description provided for @feedbackNoComment.
  ///
  /// In es, this message translates to:
  /// **'Sin comentario'**
  String get feedbackNoComment;

  /// No description provided for @feedbackEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay calificaciones'**
  String get feedbackEmptyTitle;

  /// No description provided for @feedbackEmptyBody.
  ///
  /// In es, this message translates to:
  /// **'Cuando tus clientes califiquen una visita desde el recibo, verás aquí el promedio y sus comentarios.'**
  String get feedbackEmptyBody;

  /// No description provided for @feedbackRefresh.
  ///
  /// In es, this message translates to:
  /// **'Actualizar'**
  String get feedbackRefresh;

  /// No description provided for @errorFeedbackAlready.
  ///
  /// In es, this message translates to:
  /// **'Ya calificaste esta visita. Solo se acepta una calificación por visita.'**
  String get errorFeedbackAlready;

  /// No description provided for @receiptFeedbackHint.
  ///
  /// In es, this message translates to:
  /// **'Califica tu visita: escanea el código'**
  String get receiptFeedbackHint;

  /// No description provided for @vehicleWhatsappFeedback.
  ///
  /// In es, this message translates to:
  /// **'Califica tu visita: {url}'**
  String vehicleWhatsappFeedback(String url);

  /// No description provided for @feedbackPeriodDays.
  ///
  /// In es, this message translates to:
  /// **'{days, plural, =1{1 día} other{{days} días}}'**
  String feedbackPeriodDays(int days);

  /// No description provided for @paymentOnline.
  ///
  /// In es, this message translates to:
  /// **'En línea'**
  String get paymentOnline;

  /// No description provided for @onlinePayTitle.
  ///
  /// In es, this message translates to:
  /// **'Paga desde tu celular'**
  String get onlinePayTitle;

  /// No description provided for @onlinePayDue.
  ///
  /// In es, this message translates to:
  /// **'Valor a pagar'**
  String get onlinePayDue;

  /// No description provided for @onlinePayAction.
  ///
  /// In es, this message translates to:
  /// **'Pagar en línea'**
  String get onlinePayAction;

  /// No description provided for @onlinePayHint.
  ///
  /// In es, this message translates to:
  /// **'Tarjeta, PSE o Nequi. Después de pagar tienes {minutes} minutos para salir.'**
  String onlinePayHint(int minutes);

  /// No description provided for @onlinePayChecking.
  ///
  /// In es, this message translates to:
  /// **'Confirmando tu pago…'**
  String get onlinePayChecking;

  /// No description provided for @onlinePayApproved.
  ///
  /// In es, this message translates to:
  /// **'Pago recibido. Muestra esta pantalla al salir.'**
  String get onlinePayApproved;

  /// No description provided for @onlinePayDeclined.
  ///
  /// In es, this message translates to:
  /// **'El pago no fue aprobado. Puedes intentarlo de nuevo.'**
  String get onlinePayDeclined;

  /// No description provided for @onlinePayPending.
  ///
  /// In es, this message translates to:
  /// **'Aún no confirmamos tu pago. Si ya pagaste, espera un momento.'**
  String get onlinePayPending;

  /// No description provided for @onlinePayGraceUntil.
  ///
  /// In es, this message translates to:
  /// **'Sal antes de las {time}'**
  String onlinePayGraceUntil(String time);

  /// No description provided for @onlinePayLate.
  ///
  /// In es, this message translates to:
  /// **'Si pasas de esa hora, pagas la diferencia en caja.'**
  String get onlinePayLate;

  /// No description provided for @onlinePayNothingDue.
  ///
  /// In es, this message translates to:
  /// **'No tienes nada por pagar.'**
  String get onlinePayNothingDue;

  /// No description provided for @checkOutPaidOnline.
  ///
  /// In es, this message translates to:
  /// **'Pagado en línea'**
  String get checkOutPaidOnline;

  /// No description provided for @checkOutBalanceDue.
  ///
  /// In es, this message translates to:
  /// **'Saldo en caja'**
  String get checkOutBalanceDue;

  /// No description provided for @checkOutNoCashDue.
  ///
  /// In es, this message translates to:
  /// **'Sin cobro en caja: ya pagó en línea'**
  String get checkOutNoCashDue;

  /// No description provided for @checkOutGraceExpired.
  ///
  /// In es, this message translates to:
  /// **'Venció la tolerancia de salida; se cobra la diferencia'**
  String get checkOutGraceExpired;

  /// No description provided for @checkOutOnlineUnknownOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión no se puede confirmar si este vehículo pagó en línea'**
  String get checkOutOnlineUnknownOffline;

  /// No description provided for @shiftOnlineSales.
  ///
  /// In es, this message translates to:
  /// **'Pagos en línea'**
  String get shiftOnlineSales;

  /// No description provided for @receiptPaidOnline.
  ///
  /// In es, this message translates to:
  /// **'Pagado en línea'**
  String get receiptPaidOnline;

  /// No description provided for @settingsOnlinePayments.
  ///
  /// In es, this message translates to:
  /// **'Pagos en línea'**
  String get settingsOnlinePayments;

  /// No description provided for @settingsOnlinePaymentsHint.
  ///
  /// In es, this message translates to:
  /// **'Permite que el cliente pague desde el QR del recibo. Requiere credenciales Wompi en el servidor.'**
  String get settingsOnlinePaymentsHint;

  /// No description provided for @settingsOnlineGraceMinutes.
  ///
  /// In es, this message translates to:
  /// **'Minutos para salir después de pagar'**
  String get settingsOnlineGraceMinutes;

  /// No description provided for @settingsOnlineMinAmount.
  ///
  /// In es, this message translates to:
  /// **'Valor mínimo en línea'**
  String get settingsOnlineMinAmount;

  /// No description provided for @settingsOnlineCopOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo disponible para sedes en Colombia con pesos (COP)'**
  String get settingsOnlineCopOnly;

  /// No description provided for @settingsOnlineGraceHelper.
  ///
  /// In es, this message translates to:
  /// **'Minutos que tiene el cliente para salir después de pagar en línea.'**
  String get settingsOnlineGraceHelper;

  /// No description provided for @settingsOnlineMinHelper.
  ///
  /// In es, this message translates to:
  /// **'Valor mínimo aceptado en línea, en la moneda de la sede.'**
  String get settingsOnlineMinHelper;

  /// No description provided for @settingsOnlineDisabledHint.
  ///
  /// In es, this message translates to:
  /// **'Activa los pagos en línea para editar estos valores.'**
  String get settingsOnlineDisabledHint;

  /// No description provided for @notifTypeOnlinePayment.
  ///
  /// In es, this message translates to:
  /// **'Pago en línea'**
  String get notifTypeOnlinePayment;

  /// No description provided for @notifTypeOnlinePaymentReview.
  ///
  /// In es, this message translates to:
  /// **'Pago en línea por revisar'**
  String get notifTypeOnlinePaymentReview;

  /// No description provided for @reportOnlinePayments.
  ///
  /// In es, this message translates to:
  /// **'Pagos en línea'**
  String get reportOnlinePayments;

  /// No description provided for @reportOnlineReference.
  ///
  /// In es, this message translates to:
  /// **'Referencia'**
  String get reportOnlineReference;

  /// No description provided for @errorOnlinePaymentsDisabled.
  ///
  /// In es, this message translates to:
  /// **'Los pagos en línea no están activos en esta sede'**
  String get errorOnlinePaymentsDisabled;

  /// No description provided for @errorNothingToPay.
  ///
  /// In es, this message translates to:
  /// **'No hay nada por pagar'**
  String get errorNothingToPay;

  /// No description provided for @errorAmountTooLow.
  ///
  /// In es, this message translates to:
  /// **'El valor es menor al mínimo para pagar en línea; paga en caja'**
  String get errorAmountTooLow;

  /// No description provided for @errorPaymentsNotConfigured.
  ///
  /// In es, this message translates to:
  /// **'El pago en línea no está disponible por ahora; paga en caja'**
  String get errorPaymentsNotConfigured;

  /// No description provided for @errorPaymentThrottled.
  ///
  /// In es, this message translates to:
  /// **'Demasiados intentos de pago. Intenta de nuevo en una hora o paga en caja'**
  String get errorPaymentThrottled;

  /// No description provided for @errorPaymentEventFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo registrar el pago; intenta más tarde'**
  String get errorPaymentEventFailed;

  /// No description provided for @errorInvalidLink.
  ///
  /// In es, this message translates to:
  /// **'El enlace no es válido o está incompleto'**
  String get errorInvalidLink;

  /// No description provided for @checkOutConfirmExit.
  ///
  /// In es, this message translates to:
  /// **'Confirmar salida'**
  String get checkOutConfirmExit;

  /// No description provided for @passRenewalTitle.
  ///
  /// In es, this message translates to:
  /// **'Renueva tu mensualidad'**
  String get passRenewalTitle;

  /// No description provided for @passRenewalPlate.
  ///
  /// In es, this message translates to:
  /// **'Vehículo {plate}'**
  String passRenewalPlate(String plate);

  /// No description provided for @passRenewalPeriod.
  ///
  /// In es, this message translates to:
  /// **'Nuevo periodo: {from} a {to}'**
  String passRenewalPeriod(String from, String to);

  /// No description provided for @passRenewalAmount.
  ///
  /// In es, this message translates to:
  /// **'Valor'**
  String get passRenewalAmount;

  /// No description provided for @passRenewalPay.
  ///
  /// In es, this message translates to:
  /// **'Pagar y renovar'**
  String get passRenewalPay;

  /// No description provided for @passRenewalChecking.
  ///
  /// In es, this message translates to:
  /// **'Confirmando tu pago…'**
  String get passRenewalChecking;

  /// No description provided for @passRenewalPaid.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad renovada hasta el {date}.'**
  String passRenewalPaid(String date);

  /// No description provided for @passRenewalUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Este enlace ya no está disponible. Comunícate con el parqueadero.'**
  String get passRenewalUnavailable;

  /// No description provided for @passRenewalPayAtDesk.
  ///
  /// In es, this message translates to:
  /// **'El pago en línea no está disponible por ahora; renueva en caja.'**
  String get passRenewalPayAtDesk;

  /// No description provided for @passRenewalLinkSent.
  ///
  /// In es, this message translates to:
  /// **'Enlace enviado'**
  String get passRenewalLinkSent;

  /// No description provided for @passRenewalRenewedOnline.
  ///
  /// In es, this message translates to:
  /// **'Renovada en línea'**
  String get passRenewalRenewedOnline;

  /// No description provided for @passRenewalSendLink.
  ///
  /// In es, this message translates to:
  /// **'Enviar enlace de renovación'**
  String get passRenewalSendLink;

  /// No description provided for @passRenewalLinkQueued.
  ///
  /// In es, this message translates to:
  /// **'Enlace en cola de WhatsApp'**
  String get passRenewalLinkQueued;

  /// No description provided for @settingsPassRenewal.
  ///
  /// In es, this message translates to:
  /// **'Renovación de mensualidades'**
  String get settingsPassRenewal;

  /// No description provided for @settingsPassRenewalHint.
  ///
  /// In es, this message translates to:
  /// **'Envía recordatorios por WhatsApp antes de que venza la mensualidad.'**
  String get settingsPassRenewalHint;

  /// No description provided for @settingsPassRenewalLinks.
  ///
  /// In es, this message translates to:
  /// **'Incluir enlace de pago'**
  String get settingsPassRenewalLinks;

  /// No description provided for @settingsPassRenewalLinksHint.
  ///
  /// In es, this message translates to:
  /// **'Requiere pagos en línea activos y credenciales Wompi.'**
  String get settingsPassRenewalLinksHint;

  /// No description provided for @settingsPassRenewalCadence.
  ///
  /// In es, this message translates to:
  /// **'Días de aviso (ej. 7,3,1)'**
  String get settingsPassRenewalCadence;

  /// No description provided for @settingsPassRenewalCadenceInvalid.
  ///
  /// In es, this message translates to:
  /// **'Usa hasta 5 números entre 0 y 30 separados por comas'**
  String get settingsPassRenewalCadenceInvalid;

  /// No description provided for @notifTypePassRenewalPaid.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad renovada en línea'**
  String get notifTypePassRenewalPaid;

  /// No description provided for @errorPassRenewalNotFound.
  ///
  /// In es, this message translates to:
  /// **'Enlace de renovación no válido'**
  String get errorPassRenewalNotFound;

  /// No description provided for @errorPassRenewalPaid.
  ///
  /// In es, this message translates to:
  /// **'Esta mensualidad ya fue renovada'**
  String get errorPassRenewalPaid;

  /// No description provided for @errorPassRenewalExpired.
  ///
  /// In es, this message translates to:
  /// **'El enlace de renovación venció'**
  String get errorPassRenewalExpired;

  /// No description provided for @errorPassRenewalDisabled.
  ///
  /// In es, this message translates to:
  /// **'La renovación en línea no está activa en esta sede'**
  String get errorPassRenewalDisabled;

  /// No description provided for @errorMissingOwnerPhone.
  ///
  /// In es, this message translates to:
  /// **'El vehículo no tiene teléfono del propietario'**
  String get errorMissingOwnerPhone;

  /// No description provided for @errorPassAlreadyRenewed.
  ///
  /// In es, this message translates to:
  /// **'La mensualidad ya tiene una renovación'**
  String get errorPassAlreadyRenewed;

  /// No description provided for @errorPassNotFound.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad no encontrada'**
  String get errorPassNotFound;

  /// No description provided for @navMerchants.
  ///
  /// In es, this message translates to:
  /// **'Convenios'**
  String get navMerchants;

  /// No description provided for @merchantsTitle.
  ///
  /// In es, this message translates to:
  /// **'Convenios con comercios'**
  String get merchantsTitle;

  /// No description provided for @merchantsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay convenios. Crea uno para dar descuento a los clientes de un comercio vecino.'**
  String get merchantsEmpty;

  /// No description provided for @merchantsAdd.
  ///
  /// In es, this message translates to:
  /// **'Nuevo convenio'**
  String get merchantsAdd;

  /// No description provided for @merchantFormName.
  ///
  /// In es, this message translates to:
  /// **'Nombre del comercio'**
  String get merchantFormName;

  /// No description provided for @merchantFormKind.
  ///
  /// In es, this message translates to:
  /// **'Tipo de beneficio'**
  String get merchantFormKind;

  /// No description provided for @merchantKindFreeMinutes.
  ///
  /// In es, this message translates to:
  /// **'Minutos gratis'**
  String get merchantKindFreeMinutes;

  /// No description provided for @merchantKindPercentage.
  ///
  /// In es, this message translates to:
  /// **'Porcentaje'**
  String get merchantKindPercentage;

  /// No description provided for @merchantKindFixedAmount.
  ///
  /// In es, this message translates to:
  /// **'Monto fijo'**
  String get merchantKindFixedAmount;

  /// No description provided for @merchantFormValueMinutes.
  ///
  /// In es, this message translates to:
  /// **'Minutos gratis (1-1440)'**
  String get merchantFormValueMinutes;

  /// No description provided for @merchantFormValuePercent.
  ///
  /// In es, this message translates to:
  /// **'Porcentaje (1-100)'**
  String get merchantFormValuePercent;

  /// No description provided for @merchantFormValueAmount.
  ///
  /// In es, this message translates to:
  /// **'Monto del descuento'**
  String get merchantFormValueAmount;

  /// No description provided for @merchantFormMaxAmount.
  ///
  /// In es, this message translates to:
  /// **'Tope por validación (opcional)'**
  String get merchantFormMaxAmount;

  /// No description provided for @merchantFormBilling.
  ///
  /// In es, this message translates to:
  /// **'¿Quién paga el beneficio?'**
  String get merchantFormBilling;

  /// No description provided for @merchantBillingMerchantPaid.
  ///
  /// In es, this message translates to:
  /// **'El comercio paga'**
  String get merchantBillingMerchantPaid;

  /// No description provided for @merchantBillingCourtesy.
  ///
  /// In es, this message translates to:
  /// **'Cortesía del parqueadero'**
  String get merchantBillingCourtesy;

  /// No description provided for @merchantFormDailyCap.
  ///
  /// In es, this message translates to:
  /// **'Máximo por día (opcional)'**
  String get merchantFormDailyCap;

  /// No description provided for @merchantFormMonthlyCap.
  ///
  /// In es, this message translates to:
  /// **'Máximo por mes (opcional)'**
  String get merchantFormMonthlyCap;

  /// No description provided for @merchantFormActive.
  ///
  /// In es, this message translates to:
  /// **'Activo'**
  String get merchantFormActive;

  /// No description provided for @merchantUsage.
  ///
  /// In es, this message translates to:
  /// **'Hoy {today} · Mes {month}'**
  String merchantUsage(int today, int month);

  /// No description provided for @merchantPending.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{Sin pendientes} =1{1 pendiente} other{{count} pendientes}}'**
  String merchantPending(int count);

  /// No description provided for @merchantLocked.
  ///
  /// In es, this message translates to:
  /// **'Bloqueado por PIN'**
  String get merchantLocked;

  /// No description provided for @merchantCredentialsTitle.
  ///
  /// In es, this message translates to:
  /// **'Credenciales del comercio'**
  String get merchantCredentialsTitle;

  /// No description provided for @merchantCredentialsHint.
  ///
  /// In es, this message translates to:
  /// **'Se muestran una sola vez. Entrega el enlace y el PIN al cajero del comercio.'**
  String get merchantCredentialsHint;

  /// No description provided for @merchantCredentialsLink.
  ///
  /// In es, this message translates to:
  /// **'Enlace'**
  String get merchantCredentialsLink;

  /// No description provided for @merchantCredentialsPin.
  ///
  /// In es, this message translates to:
  /// **'PIN'**
  String get merchantCredentialsPin;

  /// No description provided for @merchantCredentialsCopy.
  ///
  /// In es, this message translates to:
  /// **'Copiar'**
  String get merchantCredentialsCopy;

  /// No description provided for @merchantCredentialsNoAppUrl.
  ///
  /// In es, this message translates to:
  /// **'Falta configurar APP_URL: copia solo la ruta {path}.'**
  String merchantCredentialsNoAppUrl(String path);

  /// No description provided for @merchantResetPin.
  ///
  /// In es, this message translates to:
  /// **'Generar nuevo PIN'**
  String get merchantResetPin;

  /// No description provided for @merchantRotateToken.
  ///
  /// In es, this message translates to:
  /// **'Generar nuevo enlace y PIN'**
  String get merchantRotateToken;

  /// No description provided for @merchantDeleteConfirm.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar el convenio {name}?'**
  String merchantDeleteConfirm(String name);

  /// No description provided for @merchantPolicyTitle.
  ///
  /// In es, this message translates to:
  /// **'Convenios por vehículo'**
  String get merchantPolicyTitle;

  /// No description provided for @merchantPolicyMax.
  ///
  /// In es, this message translates to:
  /// **'Máximo de convenios por vehículo (0 = desactivar)'**
  String get merchantPolicyMax;

  /// No description provided for @merchantSettlementTitle.
  ///
  /// In es, this message translates to:
  /// **'Liquidación'**
  String get merchantSettlementTitle;

  /// No description provided for @merchantSettlementEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hubo convenios en este rango.'**
  String get merchantSettlementEmpty;

  /// No description provided for @merchantSettlementValidations.
  ///
  /// In es, this message translates to:
  /// **'Validaciones'**
  String get merchantSettlementValidations;

  /// No description provided for @merchantSettlementApplied.
  ///
  /// In es, this message translates to:
  /// **'Aplicadas'**
  String get merchantSettlementApplied;

  /// No description provided for @merchantSettlementForfeited.
  ///
  /// In es, this message translates to:
  /// **'Sin efecto'**
  String get merchantSettlementForfeited;

  /// No description provided for @merchantSettlementRevoked.
  ///
  /// In es, this message translates to:
  /// **'Revocadas'**
  String get merchantSettlementRevoked;

  /// No description provided for @merchantSettlementDiscounted.
  ///
  /// In es, this message translates to:
  /// **'Descuento otorgado'**
  String get merchantSettlementDiscounted;

  /// No description provided for @merchantSettlementOwed.
  ///
  /// In es, this message translates to:
  /// **'A cobrar al comercio'**
  String get merchantSettlementOwed;

  /// No description provided for @merchantSettlementCourtesy.
  ///
  /// In es, this message translates to:
  /// **'Cortesía del parqueadero'**
  String get merchantSettlementCourtesy;

  /// No description provided for @merchantSettlementPdfTitle.
  ///
  /// In es, this message translates to:
  /// **'Liquidación de convenios'**
  String get merchantSettlementPdfTitle;

  /// No description provided for @validateTitle.
  ///
  /// In es, this message translates to:
  /// **'Validar parqueo'**
  String get validateTitle;

  /// No description provided for @validatePlateLabel.
  ///
  /// In es, this message translates to:
  /// **'Placa del cliente'**
  String get validatePlateLabel;

  /// No description provided for @validateScanQr.
  ///
  /// In es, this message translates to:
  /// **'Escanear QR del recibo'**
  String get validateScanQr;

  /// No description provided for @validatePinLabel.
  ///
  /// In es, this message translates to:
  /// **'PIN del comercio'**
  String get validatePinLabel;

  /// No description provided for @validateSubmit.
  ///
  /// In es, this message translates to:
  /// **'Validar'**
  String get validateSubmit;

  /// No description provided for @validateBenefitMinutes.
  ///
  /// In es, this message translates to:
  /// **'{minutes} minutos gratis'**
  String validateBenefitMinutes(int minutes);

  /// No description provided for @validateBenefitPercent.
  ///
  /// In es, this message translates to:
  /// **'{percent}% de descuento'**
  String validateBenefitPercent(int percent);

  /// No description provided for @validateBenefitAmount.
  ///
  /// In es, this message translates to:
  /// **'{amount} de descuento'**
  String validateBenefitAmount(String amount);

  /// No description provided for @validateSuccess.
  ///
  /// In es, this message translates to:
  /// **'Convenio registrado: {benefit}'**
  String validateSuccess(String benefit);

  /// No description provided for @validateWrongPin.
  ///
  /// In es, this message translates to:
  /// **'PIN incorrecto. Intentos restantes: {left}'**
  String validateWrongPin(int left);

  /// No description provided for @validateLocked.
  ///
  /// In es, this message translates to:
  /// **'Demasiados intentos. Intenta de nuevo a las {time}.'**
  String validateLocked(String time);

  /// No description provided for @validateInvalidLink.
  ///
  /// In es, this message translates to:
  /// **'Este enlace no es válido. Pide uno nuevo al parqueadero.'**
  String get validateInvalidLink;

  /// No description provided for @validateAnother.
  ///
  /// In es, this message translates to:
  /// **'Validar otra placa'**
  String get validateAnother;

  /// No description provided for @deskMerchantTitle.
  ///
  /// In es, this message translates to:
  /// **'Convenio'**
  String get deskMerchantTitle;

  /// No description provided for @deskMerchantPick.
  ///
  /// In es, this message translates to:
  /// **'Elegir comercio'**
  String get deskMerchantPick;

  /// No description provided for @deskMerchantApply.
  ///
  /// In es, this message translates to:
  /// **'Aplicar convenio'**
  String get deskMerchantApply;

  /// No description provided for @deskMerchantRevoke.
  ///
  /// In es, this message translates to:
  /// **'Quitar convenio'**
  String get deskMerchantRevoke;

  /// No description provided for @deskMerchantRevokeReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo (mínimo 3 caracteres)'**
  String get deskMerchantRevokeReason;

  /// No description provided for @deskMerchantOffline.
  ///
  /// In es, this message translates to:
  /// **'Requiere conexión'**
  String get deskMerchantOffline;

  /// No description provided for @fareGross.
  ///
  /// In es, this message translates to:
  /// **'Tarifa'**
  String get fareGross;

  /// No description provided for @fareAdjustmentMerchant.
  ///
  /// In es, this message translates to:
  /// **'Convenio {name}'**
  String fareAdjustmentMerchant(String name);

  /// No description provided for @fareAmountDue.
  ///
  /// In es, this message translates to:
  /// **'A pagar'**
  String get fareAmountDue;

  /// No description provided for @errorMerchantNotFound.
  ///
  /// In es, this message translates to:
  /// **'Comercio no encontrado.'**
  String get errorMerchantNotFound;

  /// No description provided for @errorMerchantInactive.
  ///
  /// In es, this message translates to:
  /// **'Este convenio está desactivado.'**
  String get errorMerchantInactive;

  /// No description provided for @errorDuplicateMerchant.
  ///
  /// In es, this message translates to:
  /// **'Ya existe un comercio con ese nombre.'**
  String get errorDuplicateMerchant;

  /// No description provided for @errorMerchantInUse.
  ///
  /// In es, this message translates to:
  /// **'El convenio tiene validaciones: desactívalo en lugar de eliminarlo.'**
  String get errorMerchantInUse;

  /// No description provided for @errorAlreadyValidated.
  ///
  /// In es, this message translates to:
  /// **'Este comercio ya validó ese vehículo.'**
  String get errorAlreadyValidated;

  /// No description provided for @errorMerchantLimit.
  ///
  /// In es, this message translates to:
  /// **'El vehículo ya alcanzó el máximo de convenios.'**
  String get errorMerchantLimit;

  /// No description provided for @errorMerchantCap.
  ///
  /// In es, this message translates to:
  /// **'El comercio alcanzó su límite de validaciones.'**
  String get errorMerchantCap;

  /// No description provided for @errorSessionNotEligible.
  ///
  /// In es, this message translates to:
  /// **'Este vehículo tiene mensualidad: no necesita convenio.'**
  String get errorSessionNotEligible;

  /// No description provided for @errorValidationNotFound.
  ///
  /// In es, this message translates to:
  /// **'Validación no encontrada.'**
  String get errorValidationNotFound;

  /// No description provided for @errorValidationNotRevocable.
  ///
  /// In es, this message translates to:
  /// **'Solo se puede quitar una validación pendiente de un vehículo que sigue dentro.'**
  String get errorValidationNotRevocable;

  /// No description provided for @errorRevokeReasonRequired.
  ///
  /// In es, this message translates to:
  /// **'Escribe un motivo de 3 a 200 caracteres.'**
  String get errorRevokeReasonRequired;

  /// No description provided for @navPricing.
  ///
  /// In es, this message translates to:
  /// **'Tarifas dinamicas'**
  String get navPricing;

  /// No description provided for @pricingTitle.
  ///
  /// In es, this message translates to:
  /// **'Tarifas dinamicas'**
  String get pricingTitle;

  /// No description provided for @pricingEnabled.
  ///
  /// In es, this message translates to:
  /// **'Activar tarifas dinamicas'**
  String get pricingEnabled;

  /// No description provided for @pricingEnabledHint.
  ///
  /// In es, this message translates to:
  /// **'Con la opcion apagada se cobra siempre la tarifa normal.'**
  String get pricingEnabledHint;

  /// No description provided for @pricingFloor.
  ///
  /// In es, this message translates to:
  /// **'Minimo (% de la tarifa)'**
  String get pricingFloor;

  /// No description provided for @pricingCeiling.
  ///
  /// In es, this message translates to:
  /// **'Maximo (% de la tarifa)'**
  String get pricingCeiling;

  /// No description provided for @pricingRoundTo.
  ///
  /// In es, this message translates to:
  /// **'Redondear a'**
  String get pricingRoundTo;

  /// No description provided for @pricingSettingsSaved.
  ///
  /// In es, this message translates to:
  /// **'Ajustes guardados'**
  String get pricingSettingsSaved;

  /// No description provided for @pricingRulesTitle.
  ///
  /// In es, this message translates to:
  /// **'Reglas'**
  String get pricingRulesTitle;

  /// No description provided for @pricingNoRules.
  ///
  /// In es, this message translates to:
  /// **'Aun no hay reglas'**
  String get pricingNoRules;

  /// No description provided for @pricingNoRulesHint.
  ///
  /// In es, this message translates to:
  /// **'Crea una regla para subir o bajar la tarifa segun ocupacion u horario.'**
  String get pricingNoRulesHint;

  /// No description provided for @pricingAddRule.
  ///
  /// In es, this message translates to:
  /// **'Agregar regla'**
  String get pricingAddRule;

  /// No description provided for @pricingEditRule.
  ///
  /// In es, this message translates to:
  /// **'Editar regla'**
  String get pricingEditRule;

  /// No description provided for @pricingRuleName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get pricingRuleName;

  /// No description provided for @pricingRulePriority.
  ///
  /// In es, this message translates to:
  /// **'Prioridad (mayor gana)'**
  String get pricingRulePriority;

  /// No description provided for @pricingRuleGroup.
  ///
  /// In es, this message translates to:
  /// **'Tipo de vehiculo'**
  String get pricingRuleGroup;

  /// No description provided for @pricingRuleGroupAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get pricingRuleGroupAll;

  /// No description provided for @pricingRuleOccupancyFrom.
  ///
  /// In es, this message translates to:
  /// **'Ocupacion desde (%)'**
  String get pricingRuleOccupancyFrom;

  /// No description provided for @pricingRuleOccupancyTo.
  ///
  /// In es, this message translates to:
  /// **'Ocupacion hasta (%)'**
  String get pricingRuleOccupancyTo;

  /// No description provided for @pricingRuleWeekdays.
  ///
  /// In es, this message translates to:
  /// **'Dias'**
  String get pricingRuleWeekdays;

  /// No description provided for @pricingRuleFromTime.
  ///
  /// In es, this message translates to:
  /// **'Desde'**
  String get pricingRuleFromTime;

  /// No description provided for @pricingRuleToTime.
  ///
  /// In es, this message translates to:
  /// **'Hasta'**
  String get pricingRuleToTime;

  /// No description provided for @pricingRuleMultiplier.
  ///
  /// In es, this message translates to:
  /// **'Multiplicador (%)'**
  String get pricingRuleMultiplier;

  /// No description provided for @pricingRuleSurcharge.
  ///
  /// In es, this message translates to:
  /// **'Recargo fijo'**
  String get pricingRuleSurcharge;

  /// No description provided for @pricingRuleActive.
  ///
  /// In es, this message translates to:
  /// **'Activa'**
  String get pricingRuleActive;

  /// No description provided for @pricingRuleSummary.
  ///
  /// In es, this message translates to:
  /// **'{group}, {when}: {effect}'**
  String pricingRuleSummary(String group, String when, String effect);

  /// No description provided for @pricingRuleSaved.
  ///
  /// In es, this message translates to:
  /// **'Regla guardada'**
  String get pricingRuleSaved;

  /// No description provided for @pricingRuleDeleted.
  ///
  /// In es, this message translates to:
  /// **'Regla eliminada'**
  String get pricingRuleDeleted;

  /// No description provided for @pricingRuleDeleteConfirm.
  ///
  /// In es, this message translates to:
  /// **'Las entradas ya registradas conservan su tarifa. Eliminar esta regla?'**
  String get pricingRuleDeleteConfirm;

  /// No description provided for @pricingSimulate.
  ///
  /// In es, this message translates to:
  /// **'Simular'**
  String get pricingSimulate;

  /// No description provided for @pricingSimulateDays.
  ///
  /// In es, this message translates to:
  /// **'Ultimos {days} dias'**
  String pricingSimulateDays(int days);

  /// No description provided for @pricingSimIncludeDraft.
  ///
  /// In es, this message translates to:
  /// **'Incluir la regla sin guardar'**
  String get pricingSimIncludeDraft;

  /// No description provided for @pricingSimBase.
  ///
  /// In es, this message translates to:
  /// **'Cobro con tarifa normal'**
  String get pricingSimBase;

  /// No description provided for @pricingSimTotal.
  ///
  /// In es, this message translates to:
  /// **'Cobro simulado'**
  String get pricingSimTotal;

  /// No description provided for @pricingSimDelta.
  ///
  /// In es, this message translates to:
  /// **'Diferencia'**
  String get pricingSimDelta;

  /// No description provided for @pricingSimAffected.
  ///
  /// In es, this message translates to:
  /// **'{count} entradas afectadas'**
  String pricingSimAffected(int count);

  /// No description provided for @pricingSimAtLimits.
  ///
  /// In es, this message translates to:
  /// **'{floor} en el minimo, {ceiling} en el maximo'**
  String pricingSimAtLimits(int floor, int ceiling);

  /// No description provided for @pricingSimByRule.
  ///
  /// In es, this message translates to:
  /// **'Por regla'**
  String get pricingSimByRule;

  /// No description provided for @pricingSimByHour.
  ///
  /// In es, this message translates to:
  /// **'Por hora de entrada'**
  String get pricingSimByHour;

  /// No description provided for @pricingSimEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay entradas cobradas en ese periodo.'**
  String get pricingSimEmpty;

  /// No description provided for @pricingSimNote.
  ///
  /// In es, this message translates to:
  /// **'Usa tarifas y capacidad actuales y no cuenta reservas.'**
  String get pricingSimNote;

  /// No description provided for @pricingReportTitle.
  ///
  /// In es, this message translates to:
  /// **'Impacto de tarifas dinamicas'**
  String get pricingReportTitle;

  /// No description provided for @pricingReportLocked.
  ///
  /// In es, this message translates to:
  /// **'Entradas con tarifa fijada'**
  String get pricingReportLocked;

  /// No description provided for @pricingReportExtra.
  ///
  /// In es, this message translates to:
  /// **'Ingreso adicional'**
  String get pricingReportExtra;

  /// No description provided for @pricingReportDiscount.
  ///
  /// In es, this message translates to:
  /// **'Descuentos por tarifa'**
  String get pricingReportDiscount;

  /// No description provided for @pricingReportNet.
  ///
  /// In es, this message translates to:
  /// **'Efecto neto'**
  String get pricingReportNet;

  /// No description provided for @priceQuoteNow.
  ///
  /// In es, this message translates to:
  /// **'Tarifa ahora: {amount}/h'**
  String priceQuoteNow(String amount);

  /// No description provided for @priceQuoteUsually.
  ///
  /// In es, this message translates to:
  /// **'Normal: {amount}/h'**
  String priceQuoteUsually(String amount);

  /// No description provided for @priceQuoteHigher.
  ///
  /// In es, this message translates to:
  /// **'Mas alta'**
  String get priceQuoteHigher;

  /// No description provided for @priceQuoteLower.
  ///
  /// In es, this message translates to:
  /// **'Mas baja'**
  String get priceQuoteLower;

  /// No description provided for @priceQuoteOffline.
  ///
  /// In es, this message translates to:
  /// **'La tarifa se confirma al sincronizar.'**
  String get priceQuoteOffline;

  /// No description provided for @publicPriceNow.
  ///
  /// In es, this message translates to:
  /// **'Ahora {amount}/h'**
  String publicPriceNow(String amount);

  /// No description provided for @publicPriceUsually.
  ///
  /// In es, this message translates to:
  /// **'Precio normal {amount}/h'**
  String publicPriceUsually(String amount);

  /// No description provided for @publicRateLocked.
  ///
  /// In es, this message translates to:
  /// **'Tarifa fijada: {amount}/h hasta tu llegada'**
  String publicRateLocked(String amount);

  /// No description provided for @farePricingRule.
  ///
  /// In es, this message translates to:
  /// **'Tarifa dinamica: {name} ({percent})'**
  String farePricingRule(String name, String percent);

  /// No description provided for @receiptRateLine.
  ///
  /// In es, this message translates to:
  /// **'Tarifa: {name}'**
  String receiptRateLine(String name);

  /// No description provided for @fareRateLocked.
  ///
  /// In es, this message translates to:
  /// **'Tarifa fijada a la entrada'**
  String get fareRateLocked;

  /// No description provided for @errorInvalidPricingRule.
  ///
  /// In es, this message translates to:
  /// **'Revisa la regla: hay valores fuera de rango.'**
  String get errorInvalidPricingRule;

  /// No description provided for @errorDuplicatePricingRule.
  ///
  /// In es, this message translates to:
  /// **'Ya existe una regla con ese nombre.'**
  String get errorDuplicatePricingRule;

  /// No description provided for @errorPricingRuleNotFound.
  ///
  /// In es, this message translates to:
  /// **'La regla ya no existe.'**
  String get errorPricingRuleNotFound;

  /// No description provided for @errorInvalidPricingSettings.
  ///
  /// In es, this message translates to:
  /// **'Minimo, maximo o redondeo fuera de rango.'**
  String get errorInvalidPricingSettings;

  /// No description provided for @errorPricingSimulationTooLarge.
  ///
  /// In es, this message translates to:
  /// **'Demasiadas entradas: elige menos dias.'**
  String get errorPricingSimulationTooLarge;

  /// No description provided for @loyaltyTitle.
  ///
  /// In es, this message translates to:
  /// **'Fidelización'**
  String get loyaltyTitle;

  /// No description provided for @loyaltyTabProgram.
  ///
  /// In es, this message translates to:
  /// **'Programa'**
  String get loyaltyTabProgram;

  /// No description provided for @loyaltyTabMembers.
  ///
  /// In es, this message translates to:
  /// **'Clientes'**
  String get loyaltyTabMembers;

  /// No description provided for @loyaltyTabReport.
  ///
  /// In es, this message translates to:
  /// **'Reporte'**
  String get loyaltyTabReport;

  /// No description provided for @loyaltyEnabled.
  ///
  /// In es, this message translates to:
  /// **'Programa activo'**
  String get loyaltyEnabled;

  /// No description provided for @loyaltyVisitsRequired.
  ///
  /// In es, this message translates to:
  /// **'Visitas para ganar'**
  String get loyaltyVisitsRequired;

  /// No description provided for @loyaltyRewardKind.
  ///
  /// In es, this message translates to:
  /// **'Tipo de recompensa'**
  String get loyaltyRewardKind;

  /// No description provided for @loyaltyKindFreeStay.
  ///
  /// In es, this message translates to:
  /// **'Estadía gratis'**
  String get loyaltyKindFreeStay;

  /// No description provided for @loyaltyKindFixed.
  ///
  /// In es, this message translates to:
  /// **'Descuento fijo'**
  String get loyaltyKindFixed;

  /// No description provided for @loyaltyRewardMax.
  ///
  /// In es, this message translates to:
  /// **'Tope de la estadía gratis'**
  String get loyaltyRewardMax;

  /// No description provided for @loyaltyRewardFixed.
  ///
  /// In es, this message translates to:
  /// **'Valor del descuento'**
  String get loyaltyRewardFixed;

  /// No description provided for @loyaltyMinAmount.
  ///
  /// In es, this message translates to:
  /// **'Pago mínimo por visita'**
  String get loyaltyMinAmount;

  /// No description provided for @loyaltyMinMinutes.
  ///
  /// In es, this message translates to:
  /// **'Minutos mínimos por visita'**
  String get loyaltyMinMinutes;

  /// No description provided for @loyaltyRedeemMode.
  ///
  /// In es, this message translates to:
  /// **'Canje'**
  String get loyaltyRedeemMode;

  /// No description provided for @loyaltyModeAuto.
  ///
  /// In es, this message translates to:
  /// **'Automático'**
  String get loyaltyModeAuto;

  /// No description provided for @loyaltyModeOperator.
  ///
  /// In es, this message translates to:
  /// **'Lo decide el operador'**
  String get loyaltyModeOperator;

  /// No description provided for @loyaltyStackMerchant.
  ///
  /// In es, this message translates to:
  /// **'Acumular con convenios'**
  String get loyaltyStackMerchant;

  /// No description provided for @loyaltyValidDays.
  ///
  /// In es, this message translates to:
  /// **'Vigencia de la recompensa (días)'**
  String get loyaltyValidDays;

  /// No description provided for @loyaltySave.
  ///
  /// In es, this message translates to:
  /// **'Guardar programa'**
  String get loyaltySave;

  /// No description provided for @loyaltySaved.
  ///
  /// In es, this message translates to:
  /// **'Programa guardado'**
  String get loyaltySaved;

  /// No description provided for @loyaltyVisitOf.
  ///
  /// In es, this message translates to:
  /// **'Visita {current} de {total}'**
  String loyaltyVisitOf(int current, int total);

  /// No description provided for @loyaltyRewardAvailable.
  ///
  /// In es, this message translates to:
  /// **'Recompensa disponible'**
  String get loyaltyRewardAvailable;

  /// No description provided for @loyaltyRewardEarned.
  ///
  /// In es, this message translates to:
  /// **'¡Recompensa ganada!'**
  String get loyaltyRewardEarned;

  /// No description provided for @loyaltyUseReward.
  ///
  /// In es, this message translates to:
  /// **'Usar recompensa'**
  String get loyaltyUseReward;

  /// No description provided for @loyaltyDontUseNow.
  ///
  /// In es, this message translates to:
  /// **'No usar ahora'**
  String get loyaltyDontUseNow;

  /// No description provided for @loyaltyRewardLine.
  ///
  /// In es, this message translates to:
  /// **'Recompensa de fidelidad'**
  String get loyaltyRewardLine;

  /// No description provided for @loyaltyRewardExpires.
  ///
  /// In es, this message translates to:
  /// **'Vence el {date}'**
  String loyaltyRewardExpires(String date);

  /// No description provided for @loyaltyMembersEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay clientes con visitas'**
  String get loyaltyMembersEmpty;

  /// No description provided for @loyaltyEnableCta.
  ///
  /// In es, this message translates to:
  /// **'Activar el programa'**
  String get loyaltyEnableCta;

  /// No description provided for @loyaltySearchPlate.
  ///
  /// In es, this message translates to:
  /// **'Buscar placa'**
  String get loyaltySearchPlate;

  /// No description provided for @loyaltyAdjust.
  ///
  /// In es, this message translates to:
  /// **'Corregir progreso'**
  String get loyaltyAdjust;

  /// No description provided for @loyaltyAdjustDelta.
  ///
  /// In es, this message translates to:
  /// **'Cambio (+/-)'**
  String get loyaltyAdjustDelta;

  /// No description provided for @loyaltyAdjustReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo (obligatorio)'**
  String get loyaltyAdjustReason;

  /// No description provided for @loyaltyReportMembers.
  ///
  /// In es, this message translates to:
  /// **'Clientes'**
  String get loyaltyReportMembers;

  /// No description provided for @loyaltyReportCounted.
  ///
  /// In es, this message translates to:
  /// **'Visitas contadas'**
  String get loyaltyReportCounted;

  /// No description provided for @loyaltyReportSkipped.
  ///
  /// In es, this message translates to:
  /// **'Visitas no contadas'**
  String get loyaltyReportSkipped;

  /// No description provided for @loyaltyReportEarned.
  ///
  /// In es, this message translates to:
  /// **'Recompensas ganadas'**
  String get loyaltyReportEarned;

  /// No description provided for @loyaltyReportRedeemed.
  ///
  /// In es, this message translates to:
  /// **'Recompensas canjeadas'**
  String get loyaltyReportRedeemed;

  /// No description provided for @loyaltyReportDiscount.
  ///
  /// In es, this message translates to:
  /// **'Descuento otorgado'**
  String get loyaltyReportDiscount;

  /// No description provided for @loyaltyReportTopPlates.
  ///
  /// In es, this message translates to:
  /// **'Placas frecuentes'**
  String get loyaltyReportTopPlates;

  /// No description provided for @loyaltySkip_pass.
  ///
  /// In es, this message translates to:
  /// **'Pase mensual'**
  String get loyaltySkip_pass;

  /// No description provided for @loyaltySkip_lost_ticket.
  ///
  /// In es, this message translates to:
  /// **'Ticket perdido'**
  String get loyaltySkip_lost_ticket;

  /// No description provided for @loyaltySkip_exempt.
  ///
  /// In es, this message translates to:
  /// **'Exento'**
  String get loyaltySkip_exempt;

  /// No description provided for @loyaltySkip_below_amount.
  ///
  /// In es, this message translates to:
  /// **'Pago bajo el mínimo'**
  String get loyaltySkip_below_amount;

  /// No description provided for @loyaltySkip_below_minutes.
  ///
  /// In es, this message translates to:
  /// **'Estadía muy corta'**
  String get loyaltySkip_below_minutes;

  /// No description provided for @loyaltySkip_same_day.
  ///
  /// In es, this message translates to:
  /// **'Ya contó hoy'**
  String get loyaltySkip_same_day;

  /// No description provided for @loyaltySkip_reward_redeemed.
  ///
  /// In es, this message translates to:
  /// **'Usó recompensa'**
  String get loyaltySkip_reward_redeemed;

  /// No description provided for @loyaltySkip_error.
  ///
  /// In es, this message translates to:
  /// **'Error interno'**
  String get loyaltySkip_error;

  /// No description provided for @loyaltyRefreshReport.
  ///
  /// In es, this message translates to:
  /// **'Actualizar reporte'**
  String get loyaltyRefreshReport;

  /// No description provided for @loyaltyCopyCsv.
  ///
  /// In es, this message translates to:
  /// **'Copiar CSV'**
  String get loyaltyCopyCsv;

  /// No description provided for @loyaltyCsvCopied.
  ///
  /// In es, this message translates to:
  /// **'CSV copiado'**
  String get loyaltyCsvCopied;

  /// No description provided for @loyaltySharePdf.
  ///
  /// In es, this message translates to:
  /// **'Compartir PDF'**
  String get loyaltySharePdf;

  /// No description provided for @errorLoyaltyDisabled.
  ///
  /// In es, this message translates to:
  /// **'El programa de fidelización está desactivado'**
  String get errorLoyaltyDisabled;

  /// No description provided for @errorLoyaltySettings.
  ///
  /// In es, this message translates to:
  /// **'Revisa los valores del programa'**
  String get errorLoyaltySettings;

  /// No description provided for @errorLoyaltyChoice.
  ///
  /// In es, this message translates to:
  /// **'Opción de canje no válida'**
  String get errorLoyaltyChoice;

  /// No description provided for @errorNoRewardAvailable.
  ///
  /// In es, this message translates to:
  /// **'Esta placa no tiene recompensa disponible'**
  String get errorNoRewardAvailable;

  /// No description provided for @errorLoyaltyReason.
  ///
  /// In es, this message translates to:
  /// **'Escribe un motivo de 3 a 200 caracteres'**
  String get errorLoyaltyReason;

  /// No description provided for @errorLoyaltyAdjustRange.
  ///
  /// In es, this message translates to:
  /// **'El ajuste dejaría el progreso fuera de rango'**
  String get errorLoyaltyAdjustRange;

  /// No description provided for @errorLoyaltyAccountNotFound.
  ///
  /// In es, this message translates to:
  /// **'Esa placa no tiene cuenta de fidelización'**
  String get errorLoyaltyAccountNotFound;

  /// No description provided for @loyaltyReportEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay datos en el periodo'**
  String get loyaltyReportEmpty;

  /// No description provided for @navLoyalty.
  ///
  /// In es, this message translates to:
  /// **'Fidelización'**
  String get navLoyalty;

  /// No description provided for @navInvoicing.
  ///
  /// In es, this message translates to:
  /// **'Facturación'**
  String get navInvoicing;

  /// No description provided for @invoicingTitle.
  ///
  /// In es, this message translates to:
  /// **'Facturación electrónica'**
  String get invoicingTitle;

  /// No description provided for @invoicingMode.
  ///
  /// In es, this message translates to:
  /// **'Modo'**
  String get invoicingMode;

  /// No description provided for @invoicingModeOff.
  ///
  /// In es, this message translates to:
  /// **'Apagada'**
  String get invoicingModeOff;

  /// No description provided for @invoicingModeOnRequest.
  ///
  /// In es, this message translates to:
  /// **'Solo a solicitud'**
  String get invoicingModeOnRequest;

  /// No description provided for @invoicingModeAlways.
  ///
  /// In es, this message translates to:
  /// **'Siempre'**
  String get invoicingModeAlways;

  /// No description provided for @invoicingSettings.
  ///
  /// In es, this message translates to:
  /// **'Datos del emisor'**
  String get invoicingSettings;

  /// No description provided for @invoicingNit.
  ///
  /// In es, this message translates to:
  /// **'NIT del emisor'**
  String get invoicingNit;

  /// No description provided for @invoicingLegalName.
  ///
  /// In es, this message translates to:
  /// **'Razón social'**
  String get invoicingLegalName;

  /// No description provided for @invoicingMunicipality.
  ///
  /// In es, this message translates to:
  /// **'Código de municipio'**
  String get invoicingMunicipality;

  /// No description provided for @invoicingTaxRate.
  ///
  /// In es, this message translates to:
  /// **'Tarifa de impuesto (puntos básicos)'**
  String get invoicingTaxRate;

  /// No description provided for @invoicingPricesIncludeTax.
  ///
  /// In es, this message translates to:
  /// **'Los precios ya incluyen el impuesto'**
  String get invoicingPricesIncludeTax;

  /// No description provided for @invoicingResolutions.
  ///
  /// In es, this message translates to:
  /// **'Resoluciones de numeración'**
  String get invoicingResolutions;

  /// No description provided for @invoicingResolutionAdd.
  ///
  /// In es, this message translates to:
  /// **'Agregar resolución'**
  String get invoicingResolutionAdd;

  /// No description provided for @invoicingResolutionRemaining.
  ///
  /// In es, this message translates to:
  /// **'Quedan {count} números'**
  String invoicingResolutionRemaining(int count);

  /// No description provided for @invoicingDocuments.
  ///
  /// In es, this message translates to:
  /// **'Documentos'**
  String get invoicingDocuments;

  /// No description provided for @invoicingEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay documentos. Configura una resolución para empezar.'**
  String get invoicingEmpty;

  /// No description provided for @invoicingStatusPending.
  ///
  /// In es, this message translates to:
  /// **'Pendiente'**
  String get invoicingStatusPending;

  /// No description provided for @invoicingStatusSent.
  ///
  /// In es, this message translates to:
  /// **'Enviado'**
  String get invoicingStatusSent;

  /// No description provided for @invoicingStatusAccepted.
  ///
  /// In es, this message translates to:
  /// **'Aceptado'**
  String get invoicingStatusAccepted;

  /// No description provided for @invoicingStatusRejected.
  ///
  /// In es, this message translates to:
  /// **'Rechazado'**
  String get invoicingStatusRejected;

  /// No description provided for @invoicingStatusFailed.
  ///
  /// In es, this message translates to:
  /// **'Falló'**
  String get invoicingStatusFailed;

  /// No description provided for @invoicingRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar envío'**
  String get invoicingRetry;

  /// No description provided for @invoicingCreditNote.
  ///
  /// In es, this message translates to:
  /// **'Nota crédito'**
  String get invoicingCreditNote;

  /// No description provided for @invoicingCreditReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo de la nota crédito'**
  String get invoicingCreditReason;

  /// No description provided for @invoicingIssue.
  ///
  /// In es, this message translates to:
  /// **'Emitir factura electrónica'**
  String get invoicingIssue;

  /// No description provided for @invoicingIssued.
  ///
  /// In es, this message translates to:
  /// **'Documento creado: {number}'**
  String invoicingIssued(String number);

  /// No description provided for @invoicingNotConfigured.
  ///
  /// In es, this message translates to:
  /// **'El proveedor de facturación no está configurado; los documentos quedan pendientes.'**
  String get invoicingNotConfigured;

  /// No description provided for @invoicingOnlineOnly.
  ///
  /// In es, this message translates to:
  /// **'Requiere conexión'**
  String get invoicingOnlineOnly;

  /// No description provided for @fiscalCustomerSection.
  ///
  /// In es, this message translates to:
  /// **'Datos para factura (opcional)'**
  String get fiscalCustomerSection;

  /// No description provided for @fiscalDocType.
  ///
  /// In es, this message translates to:
  /// **'Tipo de documento'**
  String get fiscalDocType;

  /// No description provided for @fiscalDocNumber.
  ///
  /// In es, this message translates to:
  /// **'Número de documento'**
  String get fiscalDocNumber;

  /// No description provided for @fiscalName.
  ///
  /// In es, this message translates to:
  /// **'Nombre o razón social'**
  String get fiscalName;

  /// No description provided for @fiscalEmail.
  ///
  /// In es, this message translates to:
  /// **'Correo electrónico'**
  String get fiscalEmail;

  /// No description provided for @fiscalInvalidCustomer.
  ///
  /// In es, this message translates to:
  /// **'Revisa los datos del cliente'**
  String get fiscalInvalidCustomer;

  /// No description provided for @fiscalNotIssuedTitle.
  ///
  /// In es, this message translates to:
  /// **'El cobro está guardado. La factura electrónica no se emitió.'**
  String get fiscalNotIssuedTitle;

  /// No description provided for @fiscalUnconfirmedTitle.
  ///
  /// In es, this message translates to:
  /// **'El cobro está guardado. No pudimos confirmar si la factura electrónica se emitió.'**
  String get fiscalUnconfirmedTitle;

  /// No description provided for @fiscalQueuedTitle.
  ///
  /// In es, this message translates to:
  /// **'El cobro está guardado en este dispositivo. La factura electrónica no se emitió.'**
  String get fiscalQueuedTitle;

  /// No description provided for @fiscalCustomerIgnoredTitle.
  ///
  /// In es, this message translates to:
  /// **'El cobro está guardado. El documento {number} salió sin los datos del cliente.'**
  String fiscalCustomerIgnoredTitle(String number);

  /// No description provided for @fiscalRetryAction.
  ///
  /// In es, this message translates to:
  /// **'Reintentar factura'**
  String get fiscalRetryAction;

  /// No description provided for @fiscalRetrying.
  ///
  /// In es, this message translates to:
  /// **'Enviando de nuevo la factura electrónica…'**
  String get fiscalRetrying;

  /// No description provided for @fiscalRetrySafe.
  ///
  /// In es, this message translates to:
  /// **'Puedes reintentar aquí con los mismos datos: no se crean dos documentos.'**
  String get fiscalRetrySafe;

  /// No description provided for @fiscalLaterSession.
  ///
  /// In es, this message translates to:
  /// **'También puedes emitirla después: busca la placa en Historial y toca «Emitir factura electrónica».'**
  String get fiscalLaterSession;

  /// No description provided for @fiscalLaterQueued.
  ///
  /// In es, this message translates to:
  /// **'Cuando el cobro se sincronice, busca la placa en Historial y toca «Emitir factura electrónica».'**
  String get fiscalLaterQueued;

  /// No description provided for @fiscalLaterPass.
  ///
  /// In es, this message translates to:
  /// **'También puedes emitirla después en Mensualidades, en «Pagos sin factura».'**
  String get fiscalLaterPass;

  /// No description provided for @fiscalServerPos.
  ///
  /// In es, this message translates to:
  /// **'Unos 10 minutos después del cobro, si no hay factura, el sistema genera un documento POS. Desde ese momento, para facturar con los datos del cliente hace falta una nota crédito.'**
  String get fiscalServerPos;

  /// No description provided for @fiscalServerPosOnly.
  ///
  /// In es, this message translates to:
  /// **'Si no la emites, el sistema genera el documento POS unos 10 minutos después del cobro.'**
  String get fiscalServerPosOnly;

  /// No description provided for @fiscalIgnoredSession.
  ///
  /// In es, this message translates to:
  /// **'Este cobro ya tenía ese documento. Pide a un administrador una nota crédito en Facturación; después, busca la placa en Historial y toca «Emitir factura electrónica».'**
  String get fiscalIgnoredSession;

  /// No description provided for @fiscalIgnoredPass.
  ///
  /// In es, this message translates to:
  /// **'Este pago ya tenía ese documento. Pide a un administrador una nota crédito en Facturación; después, emite la factura en Mensualidades, en «Pagos sin factura».'**
  String get fiscalIgnoredPass;

  /// No description provided for @fiscalCustomerData.
  ///
  /// In es, this message translates to:
  /// **'Datos del cliente: {data}'**
  String fiscalCustomerData(String data);

  /// No description provided for @fiscalServerPosUnlessSent.
  ///
  /// In es, this message translates to:
  /// **'Si la conexión no vuelve en unos 10 minutos, el sistema puede generar antes un documento POS sin estos datos. Un administrador recibirá un aviso.'**
  String get fiscalServerPosUnlessSent;

  /// No description provided for @fiscalKeptServer.
  ///
  /// In es, this message translates to:
  /// **'Los datos del cliente quedaron guardados. El sistema intentará emitir la factura con ellos durante 30 días y avisará a un administrador si falla.'**
  String get fiscalKeptServer;

  /// No description provided for @fiscalKeptDevice.
  ///
  /// In es, this message translates to:
  /// **'Los datos del cliente quedaron guardados en este dispositivo. Se enviarán con tu usuario cuando haya conexión y el sistema emitirá la factura con ellos.'**
  String get fiscalKeptDevice;

  /// No description provided for @fiscalNoticeTitle.
  ///
  /// In es, this message translates to:
  /// **'Factura electrónica'**
  String get fiscalNoticeTitle;

  /// No description provided for @fiscalUninvoicedTitle.
  ///
  /// In es, this message translates to:
  /// **'Pagos sin factura'**
  String get fiscalUninvoicedTitle;

  /// No description provided for @fiscalUninvoicedPaid.
  ///
  /// In es, this message translates to:
  /// **'Pagado el {date}'**
  String fiscalUninvoicedPaid(String date);

  /// No description provided for @fiscalUninvoicedRequested.
  ///
  /// In es, this message translates to:
  /// **'Datos del cliente guardados'**
  String get fiscalUninvoicedRequested;

  /// No description provided for @fiscalConfigUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La facturación no está disponible. Revisa la conexión e inténtalo de nuevo.'**
  String get fiscalConfigUnavailable;

  /// No description provided for @entityFiscalRequest.
  ///
  /// In es, this message translates to:
  /// **'Datos para factura'**
  String get entityFiscalRequest;

  /// No description provided for @fiscalPassNoticeTitle.
  ///
  /// In es, this message translates to:
  /// **'Factura de la mensualidad'**
  String get fiscalPassNoticeTitle;

  /// No description provided for @receiptFiscalPending.
  ///
  /// In es, this message translates to:
  /// **'Documento electrónico en proceso'**
  String get receiptFiscalPending;

  /// No description provided for @notifTypeFiscalFailed.
  ///
  /// In es, this message translates to:
  /// **'Documento electrónico con problema'**
  String get notifTypeFiscalFailed;

  /// No description provided for @notifTypeFiscalResolutionLow.
  ///
  /// In es, this message translates to:
  /// **'Resolución de numeración por agotarse'**
  String get notifTypeFiscalResolutionLow;

  /// No description provided for @errorFiscalNotEnabled.
  ///
  /// In es, this message translates to:
  /// **'La facturación electrónica no está activa'**
  String get errorFiscalNotEnabled;

  /// No description provided for @errorFiscalResolutionMissing.
  ///
  /// In es, this message translates to:
  /// **'No hay resolución de numeración activa'**
  String get errorFiscalResolutionMissing;

  /// No description provided for @errorFiscalResolutionExpired.
  ///
  /// In es, this message translates to:
  /// **'La resolución de numeración venció'**
  String get errorFiscalResolutionExpired;

  /// No description provided for @errorFiscalResolutionExhausted.
  ///
  /// In es, this message translates to:
  /// **'Se agotó la numeración autorizada'**
  String get errorFiscalResolutionExhausted;

  /// No description provided for @errorFiscalSourceNotFound.
  ///
  /// In es, this message translates to:
  /// **'No se encontró la venta a facturar'**
  String get errorFiscalSourceNotFound;

  /// No description provided for @errorFiscalSourceNotBillable.
  ///
  /// In es, this message translates to:
  /// **'Esta venta no se puede facturar'**
  String get errorFiscalSourceNotBillable;

  /// No description provided for @errorInvalidFiscalCustomer.
  ///
  /// In es, this message translates to:
  /// **'Datos del cliente no válidos'**
  String get errorInvalidFiscalCustomer;

  /// No description provided for @errorFiscalDocumentNotFound.
  ///
  /// In es, this message translates to:
  /// **'Documento no encontrado'**
  String get errorFiscalDocumentNotFound;

  /// No description provided for @errorFiscalDocumentNotAccepted.
  ///
  /// In es, this message translates to:
  /// **'Solo se puede acreditar un documento aceptado'**
  String get errorFiscalDocumentNotAccepted;

  /// No description provided for @errorFiscalDocumentAlreadyCredited.
  ///
  /// In es, this message translates to:
  /// **'El documento ya tiene una nota crédito'**
  String get errorFiscalDocumentAlreadyCredited;

  /// No description provided for @errorInvalidFiscalStatus.
  ///
  /// In es, this message translates to:
  /// **'El documento no está en un estado que permita reintentar'**
  String get errorInvalidFiscalStatus;

  /// No description provided for @errorFiscalSettingsIncomplete.
  ///
  /// In es, this message translates to:
  /// **'Completa NIT, razón social y municipio'**
  String get errorFiscalSettingsIncomplete;

  /// No description provided for @errorFiscalDocumentImmutable.
  ///
  /// In es, this message translates to:
  /// **'El documento ya está numerado y no se puede modificar'**
  String get errorFiscalDocumentImmutable;

  /// No description provided for @fiscalInvoiceTitle.
  ///
  /// In es, this message translates to:
  /// **'FACTURA ELECTRÓNICA DE VENTA'**
  String get fiscalInvoiceTitle;

  /// No description provided for @fiscalPosTitle.
  ///
  /// In es, this message translates to:
  /// **'DOCUMENTO EQUIVALENTE POS'**
  String get fiscalPosTitle;

  /// No description provided for @fiscalCufe.
  ///
  /// In es, this message translates to:
  /// **'CUFE'**
  String get fiscalCufe;

  /// No description provided for @assistantTitle.
  ///
  /// In es, this message translates to:
  /// **'Asistente de reportes'**
  String get assistantTitle;

  /// No description provided for @assistantOpenTooltip.
  ///
  /// In es, this message translates to:
  /// **'Preguntar al asistente'**
  String get assistantOpenTooltip;

  /// No description provided for @assistantInputHint.
  ///
  /// In es, this message translates to:
  /// **'Pregunta sobre ingresos, tráfico o reservas'**
  String get assistantInputHint;

  /// No description provided for @assistantSend.
  ///
  /// In es, this message translates to:
  /// **'Enviar'**
  String get assistantSend;

  /// No description provided for @assistantClear.
  ///
  /// In es, this message translates to:
  /// **'Nueva conversación'**
  String get assistantClear;

  /// No description provided for @assistantEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Pregunta en lenguaje natural'**
  String get assistantEmptyTitle;

  /// No description provided for @assistantEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Las cifras salen de tus reportes y cada una muestra su fuente.'**
  String get assistantEmptyMessage;

  /// No description provided for @assistantSuggestionsTitle.
  ///
  /// In es, this message translates to:
  /// **'Prueba con'**
  String get assistantSuggestionsTitle;

  /// No description provided for @assistantSuggestRevenueMonth.
  ///
  /// In es, this message translates to:
  /// **'¿Cuánto generaron las motos el mes pasado?'**
  String get assistantSuggestRevenueMonth;

  /// No description provided for @assistantSuggestBusiestHour.
  ///
  /// In es, this message translates to:
  /// **'¿A qué hora entran más vehículos?'**
  String get assistantSuggestBusiestHour;

  /// No description provided for @assistantSuggestReservations.
  ///
  /// In es, this message translates to:
  /// **'¿Cuántas reservas web terminaron en entrada este mes?'**
  String get assistantSuggestReservations;

  /// No description provided for @assistantSuggestCompare.
  ///
  /// In es, this message translates to:
  /// **'¿Cómo van los ingresos de esta semana frente a la anterior?'**
  String get assistantSuggestCompare;

  /// No description provided for @assistantSuggestCash.
  ///
  /// In es, this message translates to:
  /// **'¿Hubo diferencias de caja en los últimos cierres?'**
  String get assistantSuggestCash;

  /// No description provided for @assistantSuggestFull.
  ///
  /// In es, this message translates to:
  /// **'¿Qué tan lleno está el parqueadero ahora?'**
  String get assistantSuggestFull;

  /// No description provided for @assistantPrivacyNote.
  ///
  /// In es, this message translates to:
  /// **'Tu pregunta y datos agregados de tus reportes se envían al proveedor de IA. No escribas placas ni nombres.'**
  String get assistantPrivacyNote;

  /// No description provided for @assistantRedacted.
  ///
  /// In es, this message translates to:
  /// **'Quitamos datos personales de tu pregunta antes de enviarla.'**
  String get assistantRedacted;

  /// No description provided for @assistantBudgetLeft.
  ///
  /// In es, this message translates to:
  /// **'Quedan {count} consultas hoy'**
  String assistantBudgetLeft(int count);

  /// No description provided for @assistantThinking.
  ///
  /// In es, this message translates to:
  /// **'Consultando tus reportes…'**
  String get assistantThinking;

  /// No description provided for @assistantStop.
  ///
  /// In es, this message translates to:
  /// **'Detener respuesta'**
  String get assistantStop;

  /// No description provided for @assistantStopped.
  ///
  /// In es, this message translates to:
  /// **'Detuviste esta respuesta.'**
  String get assistantStopped;

  /// No description provided for @assistantToolRunning.
  ///
  /// In es, this message translates to:
  /// **'Consultando {report}…'**
  String assistantToolRunning(String report);

  /// No description provided for @assistantToolDone.
  ///
  /// In es, this message translates to:
  /// **'{report}: listo'**
  String assistantToolDone(String report);

  /// No description provided for @assistantStatusNeedsClarification.
  ///
  /// In es, this message translates to:
  /// **'Necesito un dato más'**
  String get assistantStatusNeedsClarification;

  /// No description provided for @assistantStatusOutOfScope.
  ///
  /// In es, this message translates to:
  /// **'Fuera de alcance'**
  String get assistantStatusOutOfScope;

  /// No description provided for @assistantStatusNoData.
  ///
  /// In es, this message translates to:
  /// **'Sin datos en el periodo'**
  String get assistantStatusNoData;

  /// No description provided for @assistantFigures.
  ///
  /// In es, this message translates to:
  /// **'Cifras'**
  String get assistantFigures;

  /// No description provided for @assistantSourceTitle.
  ///
  /// In es, this message translates to:
  /// **'De dónde sale esta cifra'**
  String get assistantSourceTitle;

  /// No description provided for @assistantSourceReport.
  ///
  /// In es, this message translates to:
  /// **'Reporte: {rpc}'**
  String assistantSourceReport(String rpc);

  /// No description provided for @assistantSourceArgs.
  ///
  /// In es, this message translates to:
  /// **'Parámetros: {args}'**
  String assistantSourceArgs(String args);

  /// No description provided for @assistantSourcePath.
  ///
  /// In es, this message translates to:
  /// **'Campo: {path}'**
  String assistantSourcePath(String path);

  /// No description provided for @assistantSourceRaw.
  ///
  /// In es, this message translates to:
  /// **'Valor en el reporte: {value}'**
  String assistantSourceRaw(String value);

  /// No description provided for @assistantVerified.
  ///
  /// In es, this message translates to:
  /// **'Cifra verificada con el reporte'**
  String get assistantVerified;

  /// No description provided for @assistantUnverified.
  ///
  /// In es, this message translates to:
  /// **'No se pudo verificar esta cifra'**
  String get assistantUnverified;

  /// No description provided for @assistantUndefinedValue.
  ///
  /// In es, this message translates to:
  /// **'—'**
  String get assistantUndefinedValue;

  /// No description provided for @assistantCopyAnswer.
  ///
  /// In es, this message translates to:
  /// **'Copiar respuesta'**
  String get assistantCopyAnswer;

  /// No description provided for @assistantCopyFigures.
  ///
  /// In es, this message translates to:
  /// **'Copiar cifras (CSV)'**
  String get assistantCopyFigures;

  /// No description provided for @assistantCopied.
  ///
  /// In es, this message translates to:
  /// **'Copiado al portapapeles'**
  String get assistantCopied;

  /// No description provided for @assistantDisclaimer.
  ///
  /// In es, this message translates to:
  /// **'Respuesta generada por IA a partir de tus reportes. Verifica las cifras en su fuente.'**
  String get assistantDisclaimer;

  /// No description provided for @assistantNotConfiguredTitle.
  ///
  /// In es, this message translates to:
  /// **'El asistente no está activado'**
  String get assistantNotConfiguredTitle;

  /// No description provided for @assistantNotConfiguredMessage.
  ///
  /// In es, this message translates to:
  /// **'Falta la clave de la API de IA en el servidor. Consulta el runbook de secretos.'**
  String get assistantNotConfiguredMessage;

  /// No description provided for @assistantPeriod.
  ///
  /// In es, this message translates to:
  /// **'Periodo: {start} a {end}'**
  String assistantPeriod(String start, String end);

  /// No description provided for @errorAiBudget.
  ///
  /// In es, this message translates to:
  /// **'Se alcanzó el límite diario de consultas del asistente'**
  String get errorAiBudget;

  /// No description provided for @errorAiUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El asistente no está disponible en este momento'**
  String get errorAiUnavailable;

  /// No description provided for @errorAiTimeout.
  ///
  /// In es, this message translates to:
  /// **'El asistente tardó demasiado. Intenta de nuevo'**
  String get errorAiTimeout;

  /// No description provided for @errorAiUpstream.
  ///
  /// In es, this message translates to:
  /// **'El servicio de IA no respondió. Intenta de nuevo'**
  String get errorAiUpstream;

  /// No description provided for @errorAiRefused.
  ///
  /// In es, this message translates to:
  /// **'El asistente no pudo responder esta pregunta'**
  String get errorAiRefused;

  /// No description provided for @errorAiAnswerInvalid.
  ///
  /// In es, this message translates to:
  /// **'La respuesta no pasó la verificación de cifras'**
  String get errorAiAnswerInvalid;

  /// No description provided for @errorAiLimit.
  ///
  /// In es, this message translates to:
  /// **'La pregunta es demasiado amplia. Prueba con un periodo más corto'**
  String get errorAiLimit;

  /// No description provided for @errorAiQuestionInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe una pregunta válida'**
  String get errorAiQuestionInvalid;

  /// No description provided for @damageTitle.
  ///
  /// In es, this message translates to:
  /// **'Comparación de daños'**
  String get damageTitle;

  /// No description provided for @damageAdvisoryTitle.
  ///
  /// In es, this message translates to:
  /// **'Análisis orientativo con IA'**
  String get damageAdvisoryTitle;

  /// No description provided for @damageAdvisoryBody.
  ///
  /// In es, this message translates to:
  /// **'Puede pasar por alto daños o confundir reflejos y suciedad con daños. Verifica cada punto en el vehículo: la decisión es de una persona.'**
  String get damageAdvisoryBody;

  /// No description provided for @damageVerdictNone.
  ///
  /// In es, this message translates to:
  /// **'No se detectaron daños nuevos en las fotos comparadas'**
  String get damageVerdictNone;

  /// No description provided for @damageVerdictPossible.
  ///
  /// In es, this message translates to:
  /// **'Posible daño nuevo: verifica'**
  String get damageVerdictPossible;

  /// No description provided for @damageVerdictInsufficient.
  ///
  /// In es, this message translates to:
  /// **'Evidencia insuficiente para comparar'**
  String get damageVerdictInsufficient;

  /// No description provided for @damageClassPre.
  ///
  /// In es, this message translates to:
  /// **'Ya existía'**
  String get damageClassPre;

  /// No description provided for @damageClassNew.
  ///
  /// In es, this message translates to:
  /// **'Posible daño nuevo: verifica'**
  String get damageClassNew;

  /// No description provided for @damageClassUncertain.
  ///
  /// In es, this message translates to:
  /// **'Incierto'**
  String get damageClassUncertain;

  /// No description provided for @damageRun.
  ///
  /// In es, this message translates to:
  /// **'Comparar con las fotos de entrada'**
  String get damageRun;

  /// No description provided for @damageRerun.
  ///
  /// In es, this message translates to:
  /// **'Volver a analizar'**
  String get damageRerun;

  /// No description provided for @damageRunning.
  ///
  /// In es, this message translates to:
  /// **'Analizando fotos…'**
  String get damageRunning;

  /// No description provided for @damageEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay comparación'**
  String get damageEmptyTitle;

  /// No description provided for @damageEmptyNeedExit.
  ///
  /// In es, this message translates to:
  /// **'Toma fotos de salida en el check-out para poder comparar.'**
  String get damageEmptyNeedExit;

  /// No description provided for @damageEmptyNeedEntry.
  ///
  /// In es, this message translates to:
  /// **'Esta entrada no tiene fotos para comparar.'**
  String get damageEmptyNeedEntry;

  /// No description provided for @damageNotConfigured.
  ///
  /// In es, this message translates to:
  /// **'El análisis con IA no está activado en el servidor.'**
  String get damageNotConfigured;

  /// No description provided for @damageReviewConfirm.
  ///
  /// In es, this message translates to:
  /// **'Confirmar'**
  String get damageReviewConfirm;

  /// No description provided for @damageReviewDismiss.
  ///
  /// In es, this message translates to:
  /// **'Descartar'**
  String get damageReviewDismiss;

  /// No description provided for @damageReviewNoteLabel.
  ///
  /// In es, this message translates to:
  /// **'Nota (obligatoria)'**
  String get damageReviewNoteLabel;

  /// No description provided for @damageReviewAudited.
  ///
  /// In es, this message translates to:
  /// **'La decisión y la nota quedan en la auditoría.'**
  String get damageReviewAudited;

  /// No description provided for @damageExitSection.
  ///
  /// In es, this message translates to:
  /// **'Fotos de salida (opcional)'**
  String get damageExitSection;

  /// No description provided for @damageExitHint.
  ///
  /// In es, this message translates to:
  /// **'Sirven para resolver reclamos de daños. Usa los mismos ángulos que a la entrada.'**
  String get damageExitHint;

  /// No description provided for @damageExitOffline.
  ///
  /// In es, this message translates to:
  /// **'Las fotos de salida necesitan conexión.'**
  String get damageExitOffline;

  /// No description provided for @damageExitSaved.
  ///
  /// In es, this message translates to:
  /// **'Fotos de salida guardadas'**
  String get damageExitSaved;

  /// No description provided for @damageExitFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron guardar las fotos de salida'**
  String get damageExitFailed;

  /// No description provided for @damageExitSkippedOffline.
  ///
  /// In es, this message translates to:
  /// **'Salida registrada sin conexión: las fotos de salida no se guardaron.'**
  String get damageExitSkippedOffline;

  /// No description provided for @damageAddPhoto.
  ///
  /// In es, this message translates to:
  /// **'Tomar foto'**
  String get damageAddPhoto;

  /// No description provided for @damagePhotosMaxReached.
  ///
  /// In es, this message translates to:
  /// **'Máximo {max} fotos de salida'**
  String damagePhotosMaxReached(int max);

  /// No description provided for @damagePhotosCount.
  ///
  /// In es, this message translates to:
  /// **'{count} foto(s)'**
  String damagePhotosCount(int count);

  /// No description provided for @errorInsufficientEvidence.
  ///
  /// In es, this message translates to:
  /// **'Faltan fotos de entrada o de salida para comparar'**
  String get errorInsufficientEvidence;

  /// No description provided for @errorComparisonInProgress.
  ///
  /// In es, this message translates to:
  /// **'Ya hay un análisis en curso para este vehículo'**
  String get errorComparisonInProgress;

  /// No description provided for @errorComparisonExists.
  ///
  /// In es, this message translates to:
  /// **'Ya se analizó esta salida; un administrador puede repetirla'**
  String get errorComparisonExists;

  /// No description provided for @errorEvidenceUnreadable.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron leer las fotos'**
  String get errorEvidenceUnreadable;

  /// No description provided for @errorEvidenceLimit.
  ///
  /// In es, this message translates to:
  /// **'Máximo 5 fotos de salida por vehículo'**
  String get errorEvidenceLimit;

  /// No description provided for @errorFindingNotFound.
  ///
  /// In es, this message translates to:
  /// **'Hallazgo no encontrado'**
  String get errorFindingNotFound;

  /// No description provided for @errorComparisonNotFound.
  ///
  /// In es, this message translates to:
  /// **'Comparación no encontrada'**
  String get errorComparisonNotFound;

  /// No description provided for @navDevices.
  ///
  /// In es, this message translates to:
  /// **'Dispositivos'**
  String get navDevices;

  /// No description provided for @devicesTitle.
  ///
  /// In es, this message translates to:
  /// **'Dispositivos'**
  String get devicesTitle;

  /// No description provided for @devicesEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay dispositivos'**
  String get devicesEmpty;

  /// No description provided for @devicesEmptyHint.
  ///
  /// In es, this message translates to:
  /// **'Registra una cámara, barrera o hub para conectarlo.'**
  String get devicesEmptyHint;

  /// No description provided for @devicesAdd.
  ///
  /// In es, this message translates to:
  /// **'Registrar dispositivo'**
  String get devicesAdd;

  /// No description provided for @devicesKind.
  ///
  /// In es, this message translates to:
  /// **'Tipo'**
  String get devicesKind;

  /// No description provided for @devicesName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get devicesName;

  /// No description provided for @devicesRate.
  ///
  /// In es, this message translates to:
  /// **'Peticiones por minuto'**
  String get devicesRate;

  /// No description provided for @devicesStatusOnline.
  ///
  /// In es, this message translates to:
  /// **'En línea'**
  String get devicesStatusOnline;

  /// No description provided for @devicesStatusOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión'**
  String get devicesStatusOffline;

  /// No description provided for @devicesStatusNeverSeen.
  ///
  /// In es, this message translates to:
  /// **'Nunca visto'**
  String get devicesStatusNeverSeen;

  /// No description provided for @devicesStatusDisabled.
  ///
  /// In es, this message translates to:
  /// **'Deshabilitado'**
  String get devicesStatusDisabled;

  /// No description provided for @devicesRotate.
  ///
  /// In es, this message translates to:
  /// **'Rotar clave'**
  String get devicesRotate;

  /// No description provided for @devicesKeyTitle.
  ///
  /// In es, this message translates to:
  /// **'Guarda esta clave'**
  String get devicesKeyTitle;

  /// No description provided for @devicesKeyHint.
  ///
  /// In es, this message translates to:
  /// **'No se volverá a mostrar. Configúrala en el dispositivo.'**
  String get devicesKeyHint;

  /// No description provided for @devicesCopied.
  ///
  /// In es, this message translates to:
  /// **'Copiado'**
  String get devicesCopied;

  /// No description provided for @devicesEnable.
  ///
  /// In es, this message translates to:
  /// **'Habilitar'**
  String get devicesEnable;

  /// No description provided for @devicesDisable.
  ///
  /// In es, this message translates to:
  /// **'Deshabilitar'**
  String get devicesDisable;

  /// No description provided for @devicesRename.
  ///
  /// In es, this message translates to:
  /// **'Renombrar'**
  String get devicesRename;

  /// No description provided for @devicesDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar'**
  String get devicesDelete;

  /// No description provided for @devicesEvents.
  ///
  /// In es, this message translates to:
  /// **'Historial'**
  String get devicesEvents;

  /// No description provided for @devicesOfflineMinutes.
  ///
  /// In es, this message translates to:
  /// **'Minutos para marcar sin conexión'**
  String get devicesOfflineMinutes;

  /// No description provided for @devicesSaved.
  ///
  /// In es, this message translates to:
  /// **'Guardado'**
  String get devicesSaved;

  /// No description provided for @devicesDeleteConfirm.
  ///
  /// In es, this message translates to:
  /// **'El dispositivo dejará de autenticarse. ¿Eliminar?'**
  String get devicesDeleteConfirm;

  /// No description provided for @devicesLastSeen.
  ///
  /// In es, this message translates to:
  /// **'Último contacto: {when}'**
  String devicesLastSeen(String when);

  /// No description provided for @devicesCameraDown.
  ///
  /// In es, this message translates to:
  /// **'En línea, pero la cámara no da imagen'**
  String get devicesCameraDown;

  /// No description provided for @devicesFirmware.
  ///
  /// In es, this message translates to:
  /// **'Firmware: {version}'**
  String devicesFirmware(String version);

  /// No description provided for @errorInvalidDeviceKind.
  ///
  /// In es, this message translates to:
  /// **'Tipo de dispositivo no válido'**
  String get errorInvalidDeviceKind;

  /// No description provided for @errorInvalidDeviceName.
  ///
  /// In es, this message translates to:
  /// **'Nombre de dispositivo no válido'**
  String get errorInvalidDeviceName;

  /// No description provided for @errorDeviceNameTaken.
  ///
  /// In es, this message translates to:
  /// **'Ya existe un dispositivo con ese nombre'**
  String get errorDeviceNameTaken;

  /// No description provided for @errorDeviceLimit.
  ///
  /// In es, this message translates to:
  /// **'Máximo 50 dispositivos por sede'**
  String get errorDeviceLimit;

  /// No description provided for @errorDeviceNotFound.
  ///
  /// In es, this message translates to:
  /// **'Dispositivo no encontrado'**
  String get errorDeviceNotFound;

  /// No description provided for @errorDeviceUnauthorized.
  ///
  /// In es, this message translates to:
  /// **'Clave de dispositivo no válida'**
  String get errorDeviceUnauthorized;

  /// No description provided for @errorDeviceDisabled.
  ///
  /// In es, this message translates to:
  /// **'El dispositivo está deshabilitado'**
  String get errorDeviceDisabled;

  /// No description provided for @errorDeviceClockSkew.
  ///
  /// In es, this message translates to:
  /// **'Reloj del dispositivo desviado'**
  String get errorDeviceClockSkew;

  /// No description provided for @errorDeviceReplay.
  ///
  /// In es, this message translates to:
  /// **'Petición repetida'**
  String get errorDeviceReplay;

  /// No description provided for @errorDeviceRateLimited.
  ///
  /// In es, this message translates to:
  /// **'Demasiadas peticiones del dispositivo'**
  String get errorDeviceRateLimited;

  /// No description provided for @evidenceSectionEntry.
  ///
  /// In es, this message translates to:
  /// **'Fotos de entrada'**
  String get evidenceSectionEntry;

  /// No description provided for @evidenceSectionExit.
  ///
  /// In es, this message translates to:
  /// **'Fotos de salida'**
  String get evidenceSectionExit;

  /// No description provided for @damageCompareAction.
  ///
  /// In es, this message translates to:
  /// **'Comparar con las fotos de entrada'**
  String get damageCompareAction;

  /// No description provided for @guideNextPhoto.
  ///
  /// In es, this message translates to:
  /// **'Siguiente foto: {slot, select, frontLeft{esquina delantera izquierda} frontRight{esquina delantera derecha} rearRight{esquina trasera derecha} rearLeft{esquina trasera izquierda} detail{detalle de cualquier daño} other{libre}}'**
  String guideNextPhoto(String slot);

  /// No description provided for @guideRules.
  ///
  /// In es, this message translates to:
  /// **'A unos 3 m, vehículo completo en el cuadro, sin contraluz; repite las mismas esquinas a la salida.'**
  String get guideRules;

  /// No description provided for @guideSlotChip.
  ///
  /// In es, this message translates to:
  /// **'{slot, select, frontLeft{Del. izq.} frontRight{Del. der.} rearRight{Tras. der.} rearLeft{Tras. izq.} detail{Detalle} other{}}'**
  String guideSlotChip(String slot);

  /// No description provided for @guideShowIllustration.
  ///
  /// In es, this message translates to:
  /// **'Ver ejemplo'**
  String get guideShowIllustration;

  /// No description provided for @navGate.
  ///
  /// In es, this message translates to:
  /// **'Portería'**
  String get navGate;

  /// No description provided for @gateTitle.
  ///
  /// In es, this message translates to:
  /// **'Placas detectadas'**
  String get gateTitle;

  /// No description provided for @gateEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay placas por revisar'**
  String get gateEmptyTitle;

  /// No description provided for @gateEmptyBody.
  ///
  /// In es, this message translates to:
  /// **'Cuando la cámara lea una placa que necesite tu confirmación, aparecerá aquí.'**
  String get gateEmptyBody;

  /// No description provided for @gateGoToCheckIn.
  ///
  /// In es, this message translates to:
  /// **'Registrar entrada'**
  String get gateGoToCheckIn;

  /// No description provided for @gateConfirmEntry.
  ///
  /// In es, this message translates to:
  /// **'Confirmar entrada'**
  String get gateConfirmEntry;

  /// No description provided for @gateDismiss.
  ///
  /// In es, this message translates to:
  /// **'Descartar'**
  String get gateDismiss;

  /// No description provided for @gateOpenCheckOut.
  ///
  /// In es, this message translates to:
  /// **'Abrir salida'**
  String get gateOpenCheckOut;

  /// No description provided for @gateConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'Confirmar placa'**
  String get gateConfirmTitle;

  /// No description provided for @gateConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'Revisa la placa antes de abrir la sesión.'**
  String get gateConfirmBody;

  /// No description provided for @gateConfidence.
  ///
  /// In es, this message translates to:
  /// **'Confianza {percent}%'**
  String gateConfidence(int percent);

  /// No description provided for @gateVotes.
  ///
  /// In es, this message translates to:
  /// **'{count} lecturas'**
  String gateVotes(int count);

  /// No description provided for @gateDevice.
  ///
  /// In es, this message translates to:
  /// **'Cámara {name}'**
  String gateDevice(String name);

  /// No description provided for @gateSnapshotMissing.
  ///
  /// In es, this message translates to:
  /// **'Sin imagen'**
  String get gateSnapshotMissing;

  /// No description provided for @gateNeedsConnection.
  ///
  /// In es, this message translates to:
  /// **'Confirmar requiere conexión'**
  String get gateNeedsConnection;

  /// No description provided for @gateConfirmed.
  ///
  /// In es, this message translates to:
  /// **'Entrada confirmada'**
  String get gateConfirmed;

  /// No description provided for @gateDismissed.
  ///
  /// In es, this message translates to:
  /// **'Lectura descartada'**
  String get gateDismissed;

  /// No description provided for @gateDismissTitle.
  ///
  /// In es, this message translates to:
  /// **'Descartar lectura'**
  String get gateDismissTitle;

  /// No description provided for @gateDismissBody.
  ///
  /// In es, this message translates to:
  /// **'¿Descartar esta lectura sin abrir una sesión?'**
  String get gateDismissBody;

  /// No description provided for @gateReasonAssist.
  ///
  /// In es, this message translates to:
  /// **'Modo asistido'**
  String get gateReasonAssist;

  /// No description provided for @gateReasonLowConfidence.
  ///
  /// In es, this message translates to:
  /// **'Confianza baja'**
  String get gateReasonLowConfidence;

  /// No description provided for @gateReasonUnknownPlate.
  ///
  /// In es, this message translates to:
  /// **'Placa no registrada'**
  String get gateReasonUnknownPlate;

  /// No description provided for @gateReasonNoSystemOperator.
  ///
  /// In es, this message translates to:
  /// **'Sin operador del sistema'**
  String get gateReasonNoSystemOperator;

  /// No description provided for @gateReasonDuplicateSession.
  ///
  /// In es, this message translates to:
  /// **'Ya tiene una sesión abierta'**
  String get gateReasonDuplicateSession;

  /// No description provided for @gateReasonLotFull.
  ///
  /// In es, this message translates to:
  /// **'Parqueadero lleno'**
  String get gateReasonLotFull;

  /// No description provided for @gateReasonError.
  ///
  /// In es, this message translates to:
  /// **'No se pudo registrar'**
  String get gateReasonError;

  /// No description provided for @gateReasonBlacklisted.
  ///
  /// In es, this message translates to:
  /// **'Vehículo en lista negra'**
  String get gateReasonBlacklisted;

  /// No description provided for @gateReasonExitUnpaid.
  ///
  /// In es, this message translates to:
  /// **'Sale con la sesión sin cobrar'**
  String get gateReasonExitUnpaid;

  /// No description provided for @gateReasonNoOpenSession.
  ///
  /// In es, this message translates to:
  /// **'Sale sin sesión abierta'**
  String get gateReasonNoOpenSession;

  /// No description provided for @gateReasonExitPaid.
  ///
  /// In es, this message translates to:
  /// **'Salida ya pagada'**
  String get gateReasonExitPaid;

  /// No description provided for @gateSettingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Cámara de placas'**
  String get gateSettingsTitle;

  /// No description provided for @gateModeLabel.
  ///
  /// In es, this message translates to:
  /// **'Modo'**
  String get gateModeLabel;

  /// No description provided for @gateModeAssist.
  ///
  /// In es, this message translates to:
  /// **'Asistido: el operador confirma cada entrada'**
  String get gateModeAssist;

  /// No description provided for @gateModeAuto.
  ///
  /// In es, this message translates to:
  /// **'Automático: la cámara registra la entrada'**
  String get gateModeAuto;

  /// No description provided for @gateModeAutoConfirm.
  ///
  /// In es, this message translates to:
  /// **'En modo automático, una placa falsa puede abrir una sesión sin que nadie la revise. ¿Activarlo?'**
  String get gateModeAutoConfirm;

  /// No description provided for @gateMinConfidence.
  ///
  /// In es, this message translates to:
  /// **'Confianza mínima'**
  String get gateMinConfidence;

  /// No description provided for @gateAutoConfidence.
  ///
  /// In es, this message translates to:
  /// **'Confianza para modo automático'**
  String get gateAutoConfidence;

  /// No description provided for @gateMinVotes.
  ///
  /// In es, this message translates to:
  /// **'Lecturas mínimas'**
  String get gateMinVotes;

  /// No description provided for @gateVoteWindow.
  ///
  /// In es, this message translates to:
  /// **'Ventana de lecturas (s)'**
  String get gateVoteWindow;

  /// No description provided for @gateCooldown.
  ///
  /// In es, this message translates to:
  /// **'Pausa entre eventos de la misma placa (s)'**
  String get gateCooldown;

  /// No description provided for @gateDefaultCategory.
  ///
  /// In es, this message translates to:
  /// **'Categoría para placas nuevas'**
  String get gateDefaultCategory;

  /// No description provided for @gateActingUser.
  ///
  /// In es, this message translates to:
  /// **'Operador del sistema'**
  String get gateActingUser;

  /// No description provided for @gateCameraDirection.
  ///
  /// In es, this message translates to:
  /// **'Sentido de la cámara'**
  String get gateCameraDirection;

  /// No description provided for @gateDirectionEntry.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get gateDirectionEntry;

  /// No description provided for @gateDirectionExit.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get gateDirectionExit;

  /// No description provided for @gateDirectionMissing.
  ///
  /// In es, this message translates to:
  /// **'Sin sentido asignado'**
  String get gateDirectionMissing;

  /// No description provided for @gateSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get gateSave;

  /// No description provided for @gateSaved.
  ///
  /// In es, this message translates to:
  /// **'Ajustes guardados'**
  String get gateSaved;

  /// No description provided for @gateNoCamerasTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay cámaras registradas'**
  String get gateNoCamerasTitle;

  /// No description provided for @gateNoCamerasBody.
  ///
  /// In es, this message translates to:
  /// **'Registra una cámara en Dispositivos y asígnale entrada o salida.'**
  String get gateNoCamerasBody;

  /// No description provided for @gateGoToDevices.
  ///
  /// In es, this message translates to:
  /// **'Ir a Dispositivos'**
  String get gateGoToDevices;

  /// No description provided for @gateSelectOption.
  ///
  /// In es, this message translates to:
  /// **'Sin asignar'**
  String get gateSelectOption;

  /// No description provided for @gateModeAssistShort.
  ///
  /// In es, this message translates to:
  /// **'Asistido'**
  String get gateModeAssistShort;

  /// No description provided for @gateModeAutoShort.
  ///
  /// In es, this message translates to:
  /// **'Automático'**
  String get gateModeAutoShort;

  /// No description provided for @navBarrier.
  ///
  /// In es, this message translates to:
  /// **'Barrera'**
  String get navBarrier;

  /// No description provided for @barrierTitle.
  ///
  /// In es, this message translates to:
  /// **'Barreras'**
  String get barrierTitle;

  /// No description provided for @barrierEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay barreras registradas'**
  String get barrierEmptyTitle;

  /// No description provided for @barrierEmptyBody.
  ///
  /// In es, this message translates to:
  /// **'Registra una barrera en Dispositivos para controlarla desde aquí.'**
  String get barrierEmptyBody;

  /// No description provided for @barrierOpen.
  ///
  /// In es, this message translates to:
  /// **'Abrir barrera'**
  String get barrierOpen;

  /// No description provided for @barrierOpenTitle.
  ///
  /// In es, this message translates to:
  /// **'Abrir {name}'**
  String barrierOpenTitle(String name);

  /// No description provided for @barrierReasonLabel.
  ///
  /// In es, this message translates to:
  /// **'Motivo (obligatorio)'**
  String get barrierReasonLabel;

  /// No description provided for @barrierReasonHint.
  ///
  /// In es, this message translates to:
  /// **'Ej. Cliente sin ticket'**
  String get barrierReasonHint;

  /// No description provided for @barrierReasonInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe un motivo de 3 a 200 caracteres'**
  String get barrierReasonInvalid;

  /// No description provided for @barrierOpenConfirm.
  ///
  /// In es, this message translates to:
  /// **'Se registrará quién la abrió y por qué, y los administradores serán avisados.'**
  String get barrierOpenConfirm;

  /// No description provided for @barrierOpening.
  ///
  /// In es, this message translates to:
  /// **'Abriendo…'**
  String get barrierOpening;

  /// No description provided for @barrierOpened.
  ///
  /// In es, this message translates to:
  /// **'Barrera abierta'**
  String get barrierOpened;

  /// No description provided for @barrierAlreadyOpened.
  ///
  /// In es, this message translates to:
  /// **'Esta apertura ya se hizo a las {time}. Para abrir de nuevo, pulsa otra vez Abrir barrera.'**
  String barrierAlreadyOpened(String time);

  /// No description provided for @barrierOpenFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir: {reason}'**
  String barrierOpenFailed(String reason);

  /// No description provided for @barrierOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión: usa la llave o el control de la barrera'**
  String get barrierOffline;

  /// No description provided for @barrierDirectionEntry.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get barrierDirectionEntry;

  /// No description provided for @barrierDirectionExit.
  ///
  /// In es, this message translates to:
  /// **'Salida'**
  String get barrierDirectionExit;

  /// No description provided for @barrierLastCommand.
  ///
  /// In es, this message translates to:
  /// **'Última orden: {source} · {when}'**
  String barrierLastCommand(String source, String when);

  /// No description provided for @barrierSourceCheckin.
  ///
  /// In es, this message translates to:
  /// **'Entrada registrada'**
  String get barrierSourceCheckin;

  /// No description provided for @barrierSourcePaidExit.
  ///
  /// In es, this message translates to:
  /// **'Salida pagada'**
  String get barrierSourcePaidExit;

  /// No description provided for @barrierSourcePass.
  ///
  /// In es, this message translates to:
  /// **'Mensualidad reconocida'**
  String get barrierSourcePass;

  /// No description provided for @barrierSourceManual.
  ///
  /// In es, this message translates to:
  /// **'Manual'**
  String get barrierSourceManual;

  /// No description provided for @barrierSourceOnlinePayment.
  ///
  /// In es, this message translates to:
  /// **'Pago en línea'**
  String get barrierSourceOnlinePayment;

  /// No description provided for @barrierStatusQueued.
  ///
  /// In es, this message translates to:
  /// **'En cola'**
  String get barrierStatusQueued;

  /// No description provided for @barrierStatusDelivered.
  ///
  /// In es, this message translates to:
  /// **'Enviada'**
  String get barrierStatusDelivered;

  /// No description provided for @barrierStatusExecuted.
  ///
  /// In es, this message translates to:
  /// **'Ejecutada'**
  String get barrierStatusExecuted;

  /// No description provided for @barrierStatusRejected.
  ///
  /// In es, this message translates to:
  /// **'Rechazada'**
  String get barrierStatusRejected;

  /// No description provided for @barrierStatusExpired.
  ///
  /// In es, this message translates to:
  /// **'Vencida'**
  String get barrierStatusExpired;

  /// No description provided for @barrierConfigTitle.
  ///
  /// In es, this message translates to:
  /// **'Configuración de la barrera'**
  String get barrierConfigTitle;

  /// No description provided for @barrierConfigCamera.
  ///
  /// In es, this message translates to:
  /// **'Cámara asociada'**
  String get barrierConfigCamera;

  /// No description provided for @barrierConfigOpenOnCheckin.
  ///
  /// In es, this message translates to:
  /// **'Abrir al registrar entrada'**
  String get barrierConfigOpenOnCheckin;

  /// No description provided for @barrierConfigOpenOnPaidExit.
  ///
  /// In es, this message translates to:
  /// **'Abrir al pagar la salida'**
  String get barrierConfigOpenOnPaidExit;

  /// No description provided for @barrierConfigRuleNever.
  ///
  /// In es, this message translates to:
  /// **'Nunca'**
  String get barrierConfigRuleNever;

  /// No description provided for @barrierConfigRuleLpr.
  ///
  /// In es, this message translates to:
  /// **'Solo con cámara'**
  String get barrierConfigRuleLpr;

  /// No description provided for @barrierConfigRuleAlways.
  ///
  /// In es, this message translates to:
  /// **'Siempre'**
  String get barrierConfigRuleAlways;

  /// No description provided for @barrierConfigPass.
  ///
  /// In es, this message translates to:
  /// **'Abrir para mensualidades en la entrada'**
  String get barrierConfigPass;

  /// No description provided for @barrierConfigPassWarning.
  ///
  /// In es, this message translates to:
  /// **'Una placa falsa con una mensualidad vigente podría abrirla.'**
  String get barrierConfigPassWarning;

  /// No description provided for @barrierConfigHold.
  ///
  /// In es, this message translates to:
  /// **'Duración del pulso (ms)'**
  String get barrierConfigHold;

  /// No description provided for @barrierConfigMaxOpen.
  ///
  /// In es, this message translates to:
  /// **'Máximo abierta (s)'**
  String get barrierConfigMaxOpen;

  /// No description provided for @barrierConfigPostClear.
  ///
  /// In es, this message translates to:
  /// **'Cierre tras pasar (ms)'**
  String get barrierConfigPostClear;

  /// No description provided for @barrierConfigTtl.
  ///
  /// In es, this message translates to:
  /// **'Vigencia de la orden (s)'**
  String get barrierConfigTtl;

  /// No description provided for @barrierHistory.
  ///
  /// In es, this message translates to:
  /// **'Historial'**
  String get barrierHistory;

  /// No description provided for @barrierHistoryEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin órdenes registradas'**
  String get barrierHistoryEmpty;

  /// No description provided for @barrierNeedsConnection.
  ///
  /// In es, this message translates to:
  /// **'Abrir la barrera necesita conexión'**
  String get barrierNeedsConnection;

  /// No description provided for @notifTypeBarrierManual.
  ///
  /// In es, this message translates to:
  /// **'Barrera abierta manualmente'**
  String get notifTypeBarrierManual;

  /// No description provided for @notifTypeBarrierFailed.
  ///
  /// In es, this message translates to:
  /// **'La barrera no abrió'**
  String get notifTypeBarrierFailed;

  /// No description provided for @notifTypeBarrierFault.
  ///
  /// In es, this message translates to:
  /// **'Alerta en la barrera'**
  String get notifTypeBarrierFault;

  /// No description provided for @errorBarrierReason.
  ///
  /// In es, this message translates to:
  /// **'Escribe un motivo de 3 a 200 caracteres'**
  String get errorBarrierReason;

  /// No description provided for @errorBarrierOffline.
  ///
  /// In es, this message translates to:
  /// **'La barrera no está en línea'**
  String get errorBarrierOffline;

  /// No description provided for @errorBarrierBusy.
  ///
  /// In es, this message translates to:
  /// **'Ya hay una orden en curso para esta barrera'**
  String get errorBarrierBusy;

  /// No description provided for @errorBarrierRate.
  ///
  /// In es, this message translates to:
  /// **'Demasiadas aperturas manuales; espera un momento'**
  String get errorBarrierRate;

  /// No description provided for @errorBarrierCommandNotFound.
  ///
  /// In es, this message translates to:
  /// **'La orden ya no existe'**
  String get errorBarrierCommandNotFound;

  /// No description provided for @barrierSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get barrierSave;

  /// No description provided for @barrierSaved.
  ///
  /// In es, this message translates to:
  /// **'Configuración guardada'**
  String get barrierSaved;

  /// No description provided for @baySensorsTitle.
  ///
  /// In es, this message translates to:
  /// **'Sensores de bahía'**
  String get baySensorsTitle;

  /// No description provided for @baySensorFree.
  ///
  /// In es, this message translates to:
  /// **'Sensor: bahía libre'**
  String get baySensorFree;

  /// No description provided for @baySensorOccupied.
  ///
  /// In es, this message translates to:
  /// **'Sensor: bahía ocupada'**
  String get baySensorOccupied;

  /// No description provided for @baySensorStale.
  ///
  /// In es, this message translates to:
  /// **'Sensor: sin datos recientes'**
  String get baySensorStale;

  /// No description provided for @baySensorFault.
  ///
  /// In es, this message translates to:
  /// **'Sensor: falla'**
  String get baySensorFault;

  /// No description provided for @baySensorFlapping.
  ///
  /// In es, this message translates to:
  /// **'Sensor: lecturas inestables'**
  String get baySensorFlapping;

  /// No description provided for @baySensorUnmapped.
  ///
  /// In es, this message translates to:
  /// **'Sensor: sin bahía asignada'**
  String get baySensorUnmapped;

  /// No description provided for @baySensorUnknown.
  ///
  /// In es, this message translates to:
  /// **'Sensor: sin lectura'**
  String get baySensorUnknown;

  /// No description provided for @bayAlertsTitle.
  ///
  /// In es, this message translates to:
  /// **'Discrepancias de bahía'**
  String get bayAlertsTitle;

  /// No description provided for @bayAlertsHint.
  ///
  /// In es, this message translates to:
  /// **'El sensor no coincide con el sistema. Es informativo: no cambia sesiones ni capacidad.'**
  String get bayAlertsHint;

  /// No description provided for @bayAlertsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Los sensores coinciden con el sistema.'**
  String get bayAlertsEmpty;

  /// No description provided for @bayAlertOccupiedUnassigned.
  ///
  /// In es, this message translates to:
  /// **'Ocupada sin sesión'**
  String get bayAlertOccupiedUnassigned;

  /// No description provided for @bayAlertAssignedEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sesión sin vehículo'**
  String get bayAlertAssignedEmpty;

  /// No description provided for @bayAlertOutOfService.
  ///
  /// In es, this message translates to:
  /// **'Ocupada fuera de servicio'**
  String get bayAlertOutOfService;

  /// No description provided for @bayAlertDismiss.
  ///
  /// In es, this message translates to:
  /// **'Descartar'**
  String get bayAlertDismiss;

  /// No description provided for @bayAlertDismissed.
  ///
  /// In es, this message translates to:
  /// **'Discrepancia descartada'**
  String get bayAlertDismissed;

  /// No description provided for @baySensorSection.
  ///
  /// In es, this message translates to:
  /// **'Sensor de bahía'**
  String get baySensorSection;

  /// No description provided for @baySensorNone.
  ///
  /// In es, this message translates to:
  /// **'Sin sensor mapeado'**
  String get baySensorNone;

  /// No description provided for @baySensorNoneHint.
  ///
  /// In es, this message translates to:
  /// **'Mapea un canal del hub para ver la ocupación real.'**
  String get baySensorNoneHint;

  /// No description provided for @baySensorMap.
  ///
  /// In es, this message translates to:
  /// **'Mapear'**
  String get baySensorMap;

  /// No description provided for @baySensorUnmap.
  ///
  /// In es, this message translates to:
  /// **'Desmapear'**
  String get baySensorUnmap;

  /// No description provided for @baySensorUnmapTitle.
  ///
  /// In es, this message translates to:
  /// **'Desmapear el sensor'**
  String get baySensorUnmapTitle;

  /// No description provided for @baySensorSelectTitle.
  ///
  /// In es, this message translates to:
  /// **'Sensores libres'**
  String get baySensorSelectTitle;

  /// No description provided for @baySensorSelectEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay sensores libres. Conecta un hub o desmapea otro canal.'**
  String get baySensorSelectEmpty;

  /// No description provided for @baySensorThreshold.
  ///
  /// In es, this message translates to:
  /// **'Umbral de ocupación'**
  String get baySensorThreshold;

  /// No description provided for @baySensorHysteresis.
  ///
  /// In es, this message translates to:
  /// **'Histéresis'**
  String get baySensorHysteresis;

  /// No description provided for @baySensorSaveThreshold.
  ///
  /// In es, this message translates to:
  /// **'Guardar umbral'**
  String get baySensorSaveThreshold;

  /// No description provided for @baySensorSaved.
  ///
  /// In es, this message translates to:
  /// **'Sensor actualizado'**
  String get baySensorSaved;

  /// No description provided for @baySensorNoReport.
  ///
  /// In es, this message translates to:
  /// **'Sin lecturas todavía'**
  String get baySensorNoReport;

  /// No description provided for @baySensorTypeUltrasonic.
  ///
  /// In es, this message translates to:
  /// **'Ultrasónico'**
  String get baySensorTypeUltrasonic;

  /// No description provided for @baySensorTypeMagnetic.
  ///
  /// In es, this message translates to:
  /// **'Magnético'**
  String get baySensorTypeMagnetic;

  /// No description provided for @baySensorTypeContact.
  ///
  /// In es, this message translates to:
  /// **'Contacto'**
  String get baySensorTypeContact;

  /// No description provided for @baySensorHealthOk.
  ///
  /// In es, this message translates to:
  /// **'Saludable'**
  String get baySensorHealthOk;

  /// No description provided for @baySensorHealthStale.
  ///
  /// In es, this message translates to:
  /// **'Sin datos'**
  String get baySensorHealthStale;

  /// No description provided for @baySensorHealthFault.
  ///
  /// In es, this message translates to:
  /// **'Falla'**
  String get baySensorHealthFault;

  /// No description provided for @baySensorHealthFlapping.
  ///
  /// In es, this message translates to:
  /// **'Inestable'**
  String get baySensorHealthFlapping;

  /// No description provided for @baySensorHealthUnmapped.
  ///
  /// In es, this message translates to:
  /// **'Sin bahía'**
  String get baySensorHealthUnmapped;

  /// No description provided for @baySensorHealthNeverSeen.
  ///
  /// In es, this message translates to:
  /// **'Nunca visto'**
  String get baySensorHealthNeverSeen;

  /// No description provided for @baySettingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Ajustes de sensores'**
  String get baySettingsTitle;

  /// No description provided for @baySettingsDebounce.
  ///
  /// In es, this message translates to:
  /// **'Antirrebote (s)'**
  String get baySettingsDebounce;

  /// No description provided for @baySettingsStale.
  ///
  /// In es, this message translates to:
  /// **'Sin datos tras (min)'**
  String get baySettingsStale;

  /// No description provided for @baySettingsFlap.
  ///
  /// In es, this message translates to:
  /// **'Cambios por hora para alertar'**
  String get baySettingsFlap;

  /// No description provided for @baySettingsGrace.
  ///
  /// In es, this message translates to:
  /// **'Gracia de discrepancia (min)'**
  String get baySettingsGrace;

  /// No description provided for @baySettingsCooldown.
  ///
  /// In es, this message translates to:
  /// **'Enfriamiento de alerta (min)'**
  String get baySettingsCooldown;

  /// No description provided for @baySettingsHint.
  ///
  /// In es, this message translates to:
  /// **'Los sensores son informativos: nunca cambian la capacidad ni cierran sesiones.'**
  String get baySettingsHint;

  /// No description provided for @baySettingsSaved.
  ///
  /// In es, this message translates to:
  /// **'Ajustes guardados'**
  String get baySettingsSaved;

  /// No description provided for @baySensorAdminOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador puede mapear sensores'**
  String get baySensorAdminOnly;

  /// No description provided for @bayAlertSince.
  ///
  /// In es, this message translates to:
  /// **'Abierta hace {minutes} min'**
  String bayAlertSince(int minutes);

  /// No description provided for @baySensorUnmapBody.
  ///
  /// In es, this message translates to:
  /// **'El sensor dejará de reportar la bahía {code}. La bahía sigue funcionando sin sensor.'**
  String baySensorUnmapBody(String code);

  /// No description provided for @baySensorChannel.
  ///
  /// In es, this message translates to:
  /// **'Canal {channel}'**
  String baySensorChannel(int channel);

  /// No description provided for @baySensorHub.
  ///
  /// In es, this message translates to:
  /// **'Hub {name}'**
  String baySensorHub(String name);

  /// No description provided for @baySensorLastReport.
  ///
  /// In es, this message translates to:
  /// **'Última lectura {when}'**
  String baySensorLastReport(String when);

  /// No description provided for @baySensorRaw.
  ///
  /// In es, this message translates to:
  /// **'Último valor {value}'**
  String baySensorRaw(String value);

  /// No description provided for @baySensorFlaps.
  ///
  /// In es, this message translates to:
  /// **'{count} cambios en la última hora'**
  String baySensorFlaps(int count);

  /// No description provided for @baySensorThresholdHint.
  ///
  /// In es, this message translates to:
  /// **'{unit}; 0 usa el valor por defecto'**
  String baySensorThresholdHint(String unit);

  /// No description provided for @errorSensorNotFound.
  ///
  /// In es, this message translates to:
  /// **'El sensor ya no existe'**
  String get errorSensorNotFound;

  /// No description provided for @errorSensorAlreadyMapped.
  ///
  /// In es, this message translates to:
  /// **'Ese sensor ya está en otra bahía'**
  String get errorSensorAlreadyMapped;

  /// No description provided for @errorSpotHasSensor.
  ///
  /// In es, this message translates to:
  /// **'La bahía ya tiene un sensor mapeado'**
  String get errorSpotHasSensor;

  /// No description provided for @errorMismatchNotFound.
  ///
  /// In es, this message translates to:
  /// **'La discrepancia ya no existe'**
  String get errorMismatchNotFound;

  /// No description provided for @errorMismatchResolved.
  ///
  /// In es, this message translates to:
  /// **'La discrepancia ya se resolvió'**
  String get errorMismatchResolved;

  /// No description provided for @errorChannelLimit.
  ///
  /// In es, this message translates to:
  /// **'El hub alcanzó el máximo de 64 canales'**
  String get errorChannelLimit;

  /// No description provided for @bayStateFree.
  ///
  /// In es, this message translates to:
  /// **'Libre'**
  String get bayStateFree;

  /// No description provided for @bayStateOccupied.
  ///
  /// In es, this message translates to:
  /// **'Ocupada'**
  String get bayStateOccupied;

  /// No description provided for @bayStateUnknown.
  ///
  /// In es, this message translates to:
  /// **'Sin lectura'**
  String get bayStateUnknown;

  /// No description provided for @errorInvalidTemplate.
  ///
  /// In es, this message translates to:
  /// **'La plantilla de mensaje no es válida'**
  String get errorInvalidTemplate;

  /// No description provided for @errorWhatsappRateLimit.
  ///
  /// In es, this message translates to:
  /// **'Se alcanzó el límite de mensajes de WhatsApp. Intenta más tarde'**
  String get errorWhatsappRateLimit;

  /// No description provided for @errorUsernameTaken.
  ///
  /// In es, this message translates to:
  /// **'Ese nombre de usuario ya está en uso'**
  String get errorUsernameTaken;

  /// No description provided for @errorLotRequired.
  ///
  /// In es, this message translates to:
  /// **'Selecciona un parqueadero para continuar'**
  String get errorLotRequired;

  /// No description provided for @errorInvalidRole.
  ///
  /// In es, this message translates to:
  /// **'El rol indicado no es válido'**
  String get errorInvalidRole;

  /// No description provided for @errorLotAccessDenied.
  ///
  /// In es, this message translates to:
  /// **'No tienes acceso a este parqueadero'**
  String get errorLotAccessDenied;

  /// No description provided for @errorReservationExists.
  ///
  /// In es, this message translates to:
  /// **'Ya hay una reserva activa para esta placa'**
  String get errorReservationExists;

  /// No description provided for @errorReservationLimit.
  ///
  /// In es, this message translates to:
  /// **'Se alcanzó el límite de reservas. Intenta más tarde'**
  String get errorReservationLimit;

  /// No description provided for @checkInOfflineHint.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión: la entrada se guardará y se enviará al volver la red.'**
  String get checkInOfflineHint;

  /// No description provided for @checkOutOfflineHint.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión: el cobro se guardará y se enviará al volver la red.'**
  String get checkOutOfflineHint;

  /// No description provided for @checkOutQueued.
  ///
  /// In es, this message translates to:
  /// **'Cobro de {plate} guardado sin conexión; se enviará al volver la red.'**
  String checkOutQueued(String plate);

  /// No description provided for @shellUnreadSemantics.
  ///
  /// In es, this message translates to:
  /// **'{count} sin leer'**
  String shellUnreadSemantics(int count);

  /// No description provided for @shiftSurplus.
  ///
  /// In es, this message translates to:
  /// **'Sobrante'**
  String get shiftSurplus;

  /// No description provided for @shiftShortfall.
  ///
  /// In es, this message translates to:
  /// **'Faltante'**
  String get shiftShortfall;

  /// No description provided for @shiftExpectedAfter.
  ///
  /// In es, this message translates to:
  /// **'Efectivo esperado tras el movimiento: {amount}'**
  String shiftExpectedAfter(String amount);

  /// No description provided for @shiftWithdrawExceeds.
  ///
  /// In es, this message translates to:
  /// **'El retiro supera el efectivo esperado ({amount})'**
  String shiftWithdrawExceeds(String amount);

  /// No description provided for @shiftMoreActions.
  ///
  /// In es, this message translates to:
  /// **'Más acciones'**
  String get shiftMoreActions;

  /// No description provided for @shiftCountHint.
  ///
  /// In es, this message translates to:
  /// **'Cuenta todo el efectivo físico de la caja, incluido el fondo inicial.'**
  String get shiftCountHint;

  /// No description provided for @settingsFixErrors.
  ///
  /// In es, this message translates to:
  /// **'Revisa los campos marcados antes de guardar'**
  String get settingsFixErrors;

  /// No description provided for @settingsSensitiveTitle.
  ///
  /// In es, this message translates to:
  /// **'Confirmar cambios sensibles'**
  String get settingsSensitiveTitle;

  /// No description provided for @settingsSensitiveCurrency.
  ///
  /// In es, this message translates to:
  /// **'Cambiar la moneda no convierte los precios ni los registros existentes.'**
  String get settingsSensitiveCurrency;

  /// No description provided for @settingsSensitiveMinVersion.
  ///
  /// In es, this message translates to:
  /// **'Las versiones de la app anteriores a {version} quedarán bloqueadas hasta que se actualicen.'**
  String settingsSensitiveMinVersion(String version);

  /// No description provided for @settingsSensitiveConfirm.
  ///
  /// In es, this message translates to:
  /// **'Guardar de todos modos'**
  String get settingsSensitiveConfirm;

  /// No description provided for @publicBookingChosenCategory.
  ///
  /// In es, this message translates to:
  /// **'Tipo elegido: {name}'**
  String publicBookingChosenCategory(String name);

  /// No description provided for @publicBookingPhoneHelper.
  ///
  /// In es, this message translates to:
  /// **'Lo usamos para que puedas consultar o cancelar tu reserva.'**
  String get publicBookingPhoneHelper;

  /// No description provided for @publicBookingHoldUntil.
  ///
  /// In es, this message translates to:
  /// **'Tu cupo quedaría reservado hasta las {when}.'**
  String publicBookingHoldUntil(String when);

  /// No description provided for @publicBookingKeepCode.
  ///
  /// In es, this message translates to:
  /// **'Guarda este código: junto con tu celular te permite consultar o cancelar la reserva.'**
  String get publicBookingKeepCode;

  /// No description provided for @publicBookingCopyCode.
  ///
  /// In es, this message translates to:
  /// **'Copiar código'**
  String get publicBookingCopyCode;

  /// No description provided for @publicBookingCodeCopied.
  ///
  /// In es, this message translates to:
  /// **'Código copiado'**
  String get publicBookingCodeCopied;

  /// No description provided for @evidencePlateRequired.
  ///
  /// In es, this message translates to:
  /// **'Escribe la placa del recibo para continuar.'**
  String get evidencePlateRequired;

  /// No description provided for @evidenceLoadFailed.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar las evidencias. Revisa tu conexión e inténtalo de nuevo.'**
  String get evidenceLoadFailed;

  /// No description provided for @evidencePhotoTaken.
  ///
  /// In es, this message translates to:
  /// **'Tomada {when}'**
  String evidencePhotoTaken(String when);

  /// No description provided for @evidencePhotoSemantics.
  ///
  /// In es, this message translates to:
  /// **'Foto {index} de {total}, tomada {when}. Toca para ampliar.'**
  String evidencePhotoSemantics(int index, int total, String when);

  /// No description provided for @evidenceViewerHint.
  ///
  /// In es, this message translates to:
  /// **'Pellizca para acercar'**
  String get evidenceViewerHint;

  /// No description provided for @evidenceOpenOriginal.
  ///
  /// In es, this message translates to:
  /// **'Abrir original'**
  String get evidenceOpenOriginal;

  /// No description provided for @feedbackPickRating.
  ///
  /// In es, this message translates to:
  /// **'Elige de 1 a 5 estrellas para poder enviar.'**
  String get feedbackPickRating;

  /// No description provided for @historySearchAction.
  ///
  /// In es, this message translates to:
  /// **'Buscar placa'**
  String get historySearchAction;

  /// No description provided for @countryCo.
  ///
  /// In es, this message translates to:
  /// **'Colombia'**
  String get countryCo;

  /// No description provided for @countryUs.
  ///
  /// In es, this message translates to:
  /// **'Estados Unidos'**
  String get countryUs;

  /// No description provided for @countryBr.
  ///
  /// In es, this message translates to:
  /// **'Brasil'**
  String get countryBr;

  /// No description provided for @currencyBrl.
  ///
  /// In es, this message translates to:
  /// **'Real brasileño (BRL)'**
  String get currencyBrl;

  /// No description provided for @settingsCountry.
  ///
  /// In es, this message translates to:
  /// **'País'**
  String get settingsCountry;

  /// No description provided for @settingsCountryHint.
  ///
  /// In es, this message translates to:
  /// **'Define el indicativo telefónico, los formatos de placa y la zona horaria por defecto. Al cambiarlo se propone su moneda.'**
  String get settingsCountryHint;

  /// Shown under the disabled currency picker. reasons = comma-joined list of the kinds of records that lock it (e.g. 'tariffs, cash shifts').
  ///
  /// In es, this message translates to:
  /// **'La moneda no se puede cambiar: la sede ya tiene {reasons}. Los montos guardados perderían su valor.'**
  String settingsCurrencyLocked(String reasons);

  /// Lock reason noun phrase inserted into settingsCurrencyLocked.
  ///
  /// In es, this message translates to:
  /// **'cobros'**
  String get regionLockSessions;

  /// No description provided for @regionLockShifts.
  ///
  /// In es, this message translates to:
  /// **'turnos de caja'**
  String get regionLockShifts;

  /// No description provided for @regionLockPasses.
  ///
  /// In es, this message translates to:
  /// **'mensualidades'**
  String get regionLockPasses;

  /// No description provided for @regionLockTariffs.
  ///
  /// In es, this message translates to:
  /// **'tarifas'**
  String get regionLockTariffs;

  /// No description provided for @regionLockPricingRules.
  ///
  /// In es, this message translates to:
  /// **'reglas de precio'**
  String get regionLockPricingRules;

  /// No description provided for @regionLockMerchants.
  ///
  /// In es, this message translates to:
  /// **'convenios'**
  String get regionLockMerchants;

  /// No description provided for @regionLockLoyaltyRewards.
  ///
  /// In es, this message translates to:
  /// **'premios de fidelización'**
  String get regionLockLoyaltyRewards;

  /// No description provided for @settingsRegionOffline.
  ///
  /// In es, this message translates to:
  /// **'Conéctate para cambiar el país o la moneda.'**
  String get settingsRegionOffline;

  /// No description provided for @settingsRegionFiscalOn.
  ///
  /// In es, this message translates to:
  /// **'La facturación electrónica está activa: desactívala para cambiar de país o de moneda.'**
  String get settingsRegionFiscalOn;

  /// No description provided for @errorCurrencyLocked.
  ///
  /// In es, this message translates to:
  /// **'La moneda no se puede cambiar porque la sede ya tiene movimientos o tarifas.'**
  String get errorCurrencyLocked;

  /// No description provided for @errorOnlinePaymentsUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Los pagos en línea solo están disponibles para sedes en Colombia con pesos (COP).'**
  String get errorOnlinePaymentsUnavailable;

  /// No description provided for @errorFiscalUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La facturación electrónica (DIAN) solo está disponible para sedes en Colombia con pesos (COP).'**
  String get errorFiscalUnavailable;

  /// No description provided for @errorInvalidCountry.
  ///
  /// In es, this message translates to:
  /// **'País no soportado.'**
  String get errorInvalidCountry;

  /// No description provided for @errorInvalidCurrency.
  ///
  /// In es, this message translates to:
  /// **'Moneda no soportada.'**
  String get errorInvalidCurrency;

  /// No description provided for @invoicingColombiaOnly.
  ///
  /// In es, this message translates to:
  /// **'La facturación electrónica (DIAN) solo está disponible para sedes en Colombia con pesos (COP).'**
  String get invoicingColombiaOnly;

  /// Non-blocking helper under the plate field. country = localized country name.
  ///
  /// In es, this message translates to:
  /// **'Placa poco común en {country}. Verifícala; puedes continuar.'**
  String plateUnusualForCountry(String country);

  /// No description provided for @bookingPhoneHintUs.
  ///
  /// In es, this message translates to:
  /// **'212 555 1234'**
  String get bookingPhoneHintUs;

  /// No description provided for @bookingPhoneHintBr.
  ///
  /// In es, this message translates to:
  /// **'11 98765 4321'**
  String get bookingPhoneHintBr;

  /// No description provided for @bookingErrorPhoneUs.
  ///
  /// In es, this message translates to:
  /// **'Ingresa un número válido de EE. UU. (10 dígitos).'**
  String get bookingErrorPhoneUs;

  /// No description provided for @bookingErrorPhoneBr.
  ///
  /// In es, this message translates to:
  /// **'Ingresa un celular brasileño válido: DDD + 9 dígitos.'**
  String get bookingErrorPhoneBr;

  /// No description provided for @bookingEstimate.
  ///
  /// In es, this message translates to:
  /// **'Estimado por {hours} h: {amount}'**
  String bookingEstimate(int hours, String amount);

  /// No description provided for @bookingEstimateNote.
  ///
  /// In es, this message translates to:
  /// **'Valor de referencia si entras ahora. El cobro final depende del tiempo real de estadía.'**
  String get bookingEstimateNote;

  /// No description provided for @notifTypeFeedbackLow.
  ///
  /// In es, this message translates to:
  /// **'Calificación baja'**
  String get notifTypeFeedbackLow;

  /// No description provided for @settingsTimezone.
  ///
  /// In es, this message translates to:
  /// **'Zona horaria'**
  String get settingsTimezone;

  /// No description provided for @settingsTimezoneHint.
  ///
  /// In es, this message translates to:
  /// **'Define a qué día pertenece cada movimiento en reportes, tarifas nocturnas y mensualidades.'**
  String get settingsTimezoneHint;

  /// No description provided for @settingsSensitiveTimezone.
  ///
  /// In es, this message translates to:
  /// **'Cambiar la zona horaria mueve la hora de corte del día: los reportes y las tarifas nocturnas se calcularán con la nueva zona.'**
  String get settingsSensitiveTimezone;

  /// No description provided for @errorInvalidTimezone.
  ///
  /// In es, this message translates to:
  /// **'Zona horaria no válida.'**
  String get errorInvalidTimezone;

  /// No description provided for @settingsBookingProtection.
  ///
  /// In es, this message translates to:
  /// **'Protección de reservas web'**
  String get settingsBookingProtection;

  /// No description provided for @settingsBookingCaptcha.
  ///
  /// In es, this message translates to:
  /// **'Exigir captcha al reservar'**
  String get settingsBookingCaptcha;

  /// No description provided for @settingsBookingCaptchaHint.
  ///
  /// In es, this message translates to:
  /// **'El cliente completa una verificación de Cloudflare Turnstile antes de reservar en línea.'**
  String get settingsBookingCaptchaHint;

  /// No description provided for @settingsBookingCaptchaMissingKey.
  ///
  /// In es, this message translates to:
  /// **'No se puede activar: esta versión de la app no tiene la clave de sitio de Turnstile (TURNSTILE_SITE_KEY) y nadie podría reservar en línea.'**
  String get settingsBookingCaptchaMissingKey;

  /// No description provided for @settingsBookingCaptchaBlocked.
  ///
  /// In es, this message translates to:
  /// **'El captcha está activo, pero esta versión de la app no tiene la clave de sitio de Turnstile (TURNSTILE_SITE_KEY). Es posible que nadie pueda reservar en línea: desactívalo o pide que configuren la clave.'**
  String get settingsBookingCaptchaBlocked;

  /// No description provided for @settingsBookingSecretMissing.
  ///
  /// In es, this message translates to:
  /// **'No se puede activar: el servidor no tiene la clave secreta de Turnstile (TURNSTILE_SECRET_KEY) y rechazaría todas las reservas web de esta sede. Pide que la configuren y vuelve a abrir Ajustes.'**
  String get settingsBookingSecretMissing;

  /// No description provided for @settingsBookingSecretBlocked.
  ///
  /// In es, this message translates to:
  /// **'El captcha está activo, pero el servidor no tiene la clave secreta de Turnstile (TURNSTILE_SECRET_KEY) y rechaza todas las reservas web de esta sede. Desactívalo o pide que configuren la clave.'**
  String get settingsBookingSecretBlocked;

  /// No description provided for @settingsBookingLimit.
  ///
  /// In es, this message translates to:
  /// **'Reservas web por hora'**
  String get settingsBookingLimit;

  /// No description provided for @settingsBookingLimitHint.
  ///
  /// In es, this message translates to:
  /// **'Máximo de reservas en línea que acepta la sede en una hora (1 a 1000).'**
  String get settingsBookingLimitHint;

  /// No description provided for @settingsBookingLimitInvalid.
  ///
  /// In es, this message translates to:
  /// **'Escribe un número entre 1 y 1000'**
  String get settingsBookingLimitInvalid;

  /// No description provided for @settingsBookingSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar protección'**
  String get settingsBookingSave;

  /// No description provided for @settingsBookingSaved.
  ///
  /// In es, this message translates to:
  /// **'Protección de reservas guardada'**
  String get settingsBookingSaved;

  /// No description provided for @settingsBookingEmpty.
  ///
  /// In es, this message translates to:
  /// **'Esta sede todavía no tiene ajustes de reservas web.'**
  String get settingsBookingEmpty;

  /// No description provided for @settingsBookingConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Activar el captcha?'**
  String get settingsBookingConfirmTitle;

  /// No description provided for @settingsBookingConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'La app no puede comprobar si el servidor tiene la clave secreta de Turnstile (TURNSTILE_SECRET_KEY). Si falta o es incorrecta, se bloquearán todas las reservas en línea de esta sede. Haz una reserva de prueba después de activarlo; puedes desactivarlo aquí en cualquier momento.'**
  String get settingsBookingConfirmBody;

  /// No description provided for @settingsBookingConfirm.
  ///
  /// In es, this message translates to:
  /// **'Activar captcha'**
  String get settingsBookingConfirm;

  /// No description provided for @errorWithdrawalExceedsCash.
  ///
  /// In es, this message translates to:
  /// **'El retiro supera el efectivo del turno. Disponible: {amount}.'**
  String errorWithdrawalExceedsCash(String amount);

  /// No description provided for @errorExitMethodAdmin.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador puede cerrar como exento, o como mensualidad sin una vigente. Elige otro medio de pago o pide ayuda a un administrador.'**
  String get errorExitMethodAdmin;

  /// No description provided for @checkoutAdminOnlyExempt.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador puede cerrar como exento.'**
  String get checkoutAdminOnlyExempt;

  /// No description provided for @checkoutAdminOnlyNoPass.
  ///
  /// In es, this message translates to:
  /// **'Solo un administrador puede cerrar como exento o como mensualidad: no consta una vigente. Si el vehículo la tiene, se aplicará al registrar la salida.'**
  String get checkoutAdminOnlyNoPass;

  /// No description provided for @syncExitNeedsAdmin.
  ///
  /// In es, this message translates to:
  /// **'La salida no se registró y el vehículo sigue abierto: solo un administrador puede cerrarla como exenta, o como mensualidad sin una vigente. Pide a un administrador que la cierre en Salida y descarta este aviso. Si el cliente pagó, descártalo y regístrala de nuevo con el medio de pago que usó.'**
  String get syncExitNeedsAdmin;

  /// No description provided for @notifTypeExitBackdated.
  ///
  /// In es, this message translates to:
  /// **'Salida con hora anterior'**
  String get notifTypeExitBackdated;

  /// No description provided for @notifTypeExitFreeValidation.
  ///
  /// In es, this message translates to:
  /// **'Salida sin cobro'**
  String get notifTypeExitFreeValidation;

  /// No description provided for @errorFiscalCustomerLost.
  ///
  /// In es, this message translates to:
  /// **'Los datos del cliente escritos para la factura no se guardaron en este equipo. Pídelos de nuevo.'**
  String get errorFiscalCustomerLost;

  /// No description provided for @checkOutLostTitle.
  ///
  /// In es, this message translates to:
  /// **'Revisa el cobro de {plate}'**
  String checkOutLostTitle(String plate);

  /// No description provided for @checkOutLostBody.
  ///
  /// In es, this message translates to:
  /// **'La estadía ya está cerrada, pero su recibo no llegó a este equipo.'**
  String get checkOutLostBody;

  /// No description provided for @checkOutLostAction.
  ///
  /// In es, this message translates to:
  /// **'Recuperar recibo'**
  String get checkOutLostAction;

  /// No description provided for @alreadyStoredChangesLost.
  ///
  /// In es, this message translates to:
  /// **'Lo que cambiaste después no se guardó.'**
  String get alreadyStoredChangesLost;

  /// No description provided for @checkInStoredTitle.
  ///
  /// In es, this message translates to:
  /// **'{plate} ya había quedado registrado'**
  String checkInStoredTitle(String plate);

  /// No description provided for @checkInStoredEntry.
  ///
  /// In es, this message translates to:
  /// **'El primer intento sí se guardó. Entrada: {time}'**
  String checkInStoredEntry(String time);

  /// No description provided for @checkInStoredSpot.
  ///
  /// In es, this message translates to:
  /// **'Puesto: {spot}'**
  String checkInStoredSpot(String spot);

  /// No description provided for @checkInStoredKeys.
  ///
  /// In es, this message translates to:
  /// **'Deja las llaves: {answer}'**
  String checkInStoredKeys(String answer);

  /// No description provided for @checkInStoredPhotos.
  ///
  /// In es, this message translates to:
  /// **'Fotos guardadas: {count}'**
  String checkInStoredPhotos(String count);

  /// No description provided for @checkInStoredOpen.
  ///
  /// In es, this message translates to:
  /// **'Ver el tiquete'**
  String get checkInStoredOpen;

  /// No description provided for @passPaymentStoredTitle.
  ///
  /// In es, this message translates to:
  /// **'El pago ya había quedado registrado'**
  String get passPaymentStoredTitle;

  /// No description provided for @passPaymentStoredBody.
  ///
  /// In es, this message translates to:
  /// **'El primer intento sí se guardó: {amount}, {method}.'**
  String passPaymentStoredBody(String amount, String method);

  /// No description provided for @passReceiptTitle.
  ///
  /// In es, this message translates to:
  /// **'Recibo de mensualidad'**
  String get passReceiptTitle;

  /// No description provided for @passReceiptView.
  ///
  /// In es, this message translates to:
  /// **'Ver recibo'**
  String get passReceiptView;

  /// No description provided for @passReceiptViewOf.
  ///
  /// In es, this message translates to:
  /// **'Ver el recibo de pago de {plate}'**
  String passReceiptViewOf(String plate);

  /// No description provided for @passReceiptPlate.
  ///
  /// In es, this message translates to:
  /// **'Placa'**
  String get passReceiptPlate;

  /// No description provided for @passReceiptHolder.
  ///
  /// In es, this message translates to:
  /// **'Titular'**
  String get passReceiptHolder;

  /// No description provided for @passReceiptPeriod.
  ///
  /// In es, this message translates to:
  /// **'Periodo'**
  String get passReceiptPeriod;

  /// No description provided for @passReceiptCharge.
  ///
  /// In es, this message translates to:
  /// **'Fecha del cobro'**
  String get passReceiptCharge;

  /// No description provided for @passReceiptPaidAt.
  ///
  /// In es, this message translates to:
  /// **'Fecha de pago'**
  String get passReceiptPaidAt;

  /// No description provided for @passReceiptNumber.
  ///
  /// In es, this message translates to:
  /// **'Pago No.'**
  String get passReceiptNumber;

  /// No description provided for @passReceiptRegisteredBy.
  ///
  /// In es, this message translates to:
  /// **'Registrado por'**
  String get passReceiptRegisteredBy;

  /// No description provided for @passReceiptVoided.
  ///
  /// In es, this message translates to:
  /// **'PAGO ANULADO: este recibo no prueba un pago'**
  String get passReceiptVoided;

  /// No description provided for @errorPassNotPaid.
  ///
  /// In es, this message translates to:
  /// **'Esta mensualidad no tiene un pago registrado'**
  String get errorPassNotPaid;

  /// No description provided for @errorPassReceiptUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El servidor aún no permite reimprimir este recibo. Pide que lo actualicen.'**
  String get errorPassReceiptUnavailable;

  /// No description provided for @passFilters.
  ///
  /// In es, this message translates to:
  /// **'Filtros'**
  String get passFilters;

  /// No description provided for @passFiltersCount.
  ///
  /// In es, this message translates to:
  /// **'Filtros ({count})'**
  String passFiltersCount(int count);

  /// No description provided for @passFiltersActive.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{Filtros} one{Filtros, 1 activo} other{Filtros, {count} activos}}'**
  String passFiltersActive(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
