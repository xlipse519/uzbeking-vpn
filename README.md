# UzbekingVPN

Android • Flutter 3.50.3 / Dart 3.14.3 • JDK 17 • Android SDK 36 • minSdk 24. Открывайте в Android Studio папку с pubspec.yaml, а не только android/. Нужны Flutter и Dart plugins, Android SDK Platform 36, Build Tools, command-line tools, NDK версии из flutter.ndkVersion и доступ к pub.dev, Maven Central и Google Maven.

## Файлы

- `pubspec.yaml`, `pubspec.lock` — версии зависимостей. `material_ui`, `flutter_vless`, `workmanager`, `flutter_secure_storage`, `mobile_scanner`, `image_picker`, `path_provider`, `url_launcher`.
- `lib/main.dart` — приложение, главная, нижний список выбора, подписки, диагностика, настройки, камера QR и кнопка VPN.
- `lib/controller.dart` — ChangeNotifier, настройки, состояние Xray, логи, жизненный цикл, счётчики.
- `lib/services.dart` — Endpoint, Source, парсер FlutterVless.parseMany, защищённое хранилище, HTTP, WorkManager, четыре TCP-пробы, Tunnel и MTProto. Нативный адаптер и Android VpnService входят в flutter_vless_android, подключаются через Flutter plugin registrant и manifest merger. Нативный runtime загружается Gradle из Maven Central. Дополнительно устанавливать Xray на телефон не нужно.
- `android/app/src/main/` — приложение `app.uzbekingvpn`, манифест, MainActivity, значки и ресурсы.
- `android/app/build.gradle.kts`, `android/app/proguard-rules.pro` — подпись, R8 и сокращение ресурсов.
- `assets/alpine.jpg` — стандартный фон.
- `test/widget_test.dart` — проверки парсера, формата кэша, дедупликации и навигации.

## Сервер

Клиент не обращается к панели управления 3x-ui или к файловой системе VPS. Добавляйте публичный HTTPS URL подписки из панели либо импортируйте VLESS, Base64-список или JSON профили Xray через текстовое поле/QR. Только доверенные профили: конфигурация Xray может задавать маршрутизацию, DNS и выходы. Непроверенные сторонние конфиги не используйте. Предел ответа после распаковки 2 МиБ, до 512 узлов в источнике. Используйте конечный адрес без редиректов. В ответе 200 поддерживаются ETag и Subscription-Userinfo с expire в Unix-секундах. При следующем запросе отправляется If-None-Match; при 304 сохраняется кэш. Статус «Загружена» без expire не означает оплаченную подписку. Удаление источника удаляет локальные данные после перезаписи кэша и не отменяет доступ на сервере.

Для кнопки «Наш прокси» переменная сборки `MTPROTO_URL` должна содержать полный публичный HTTPS URL существующего маршрута Express. Контракт: GET без перенаправлений, HTTP 200, Content-Type application/json, поле `secret` — непустая строка секрета MTProto. Рекомендуется Cache-Control: no-store. Согласуйте этот формат с вашим API. Авторизация через bearer или cookies не реализована; не встраивайте токены панели и секреты в приложение. Если используется пользовательская авторизация, перед публикацией подключите авторизованную сессию в Subscriptions.proxy. При отсутствии URL кнопка сообщает об ошибке конфигурации. Секрет не записывается в кэш или журнал клиента; он передаётся внешнему обработчику ссылки https://t.me/proxy для subuzbeking.duckdns.org:2443. Убедитесь, что установлен Telegram и ссылка открывается в нужном приложении.

## Сборка

1. В Android Studio выберите JDK 17, установите SDK, подключите физическое устройство с USB debugging. В терминале из корня проекта выполните `flutter doctor -v`, `flutter pub get`, `flutter analyze`, `flutter test`. Для запуска через IDE добавьте `--dart-define=MTPROTO_URL=` с фактическим адресом в Additional run args. Для терминала ниже задайте переменную окружения MTPROTO_URL полным адресом маршрута.
2. Отладка: `flutter run --dart-define=MTPROTO_URL="$MTPROTO_URL"`. Добавьте подписку, выберите сервер и разрешите системный запрос VPN. Серверы для теста и секреты не предустановлены. Перед изменением профиля отключите соединение. Автоподключение работает при запуске приложения, а не при загрузке ОС. Исключения задаются Android package ID через запятую и применяются при следующем подключении.
3. Создайте собственное хранилище ключей через Android Studio или `keytool -genkeypair -v -keystore "$HOME/uzbekingvpn.jks" -alias uzbekingvpn -keyalg RSA -keysize 3072 -validity 10000`. Не публикуйте ключ. В `android/key.properties` укажите четыре свойства, каждое отдельной строкой `имя=значение`: storeFile (абсолютный путь с прямыми слешами), storePassword, keyAlias, keyPassword. Файл исключён из Git. Без него release-сборка останавливается.
4. `flutter build apk --release --split-per-abi --obfuscate --split-debug-info=../UzbekingVPN-symbols --dart-define=MTPROTO_URL="$MTPROTO_URL"`. Выход: `build/app/outputs/flutter-apk/`. Установите APK для ABI устройства. Для стора: `flutter build appbundle --release --dart-define=MTPROTO_URL="$MTPROTO_URL"`. Сохраняйте карту R8 и символы отдельно от приложения.

## Перед публикацией

- Запустите release на устройстве. Проверьте выдачу и отзыв разрешения VPN, отключение из уведомления, смену Wi-Fi и LTE, перезапуск приложения, исключения и восстановление после сна. Проверьте внешний IP, DNS и IPv6 с VPN и без него. Состояние CONNECTED отражает запуск VPN, а не прохождение трафика до конкретного сайта. Пинг — время установки TCP-соединения с адресом сервера, не ICMP и не тест доступности туннеля.
- На HTTPS-сервере проверьте 200 → 304 и смену ETag, ошибку 5xx, работу с последним сохранённым списком. WorkManager обновляет только URL при наличии сети примерно каждые 6 ч; Android может отложить запуск. Кэш перечитывается при возврате в приложение без активного соединения. Подписка меняет список, а не активный туннель. Повторные запросы объединяются в одном экземпляре, отдельные фоновые записи защищены эксклюзивным файлом.
- Для производительности: `flutter run --profile --dart-define=MTPROTO_URL="$MTPROTO_URL"`. В DevTools Performance запишите прокрутку длинного списка, смену фона и подключение. Цели для UI и Raster — до 16,7 мс при 60 Гц и 8,3 мс при 120 Гц. В Memory сравните снимки после повторных открытий списков и галереи. В Android Studio Profiler проверьте отсутствие опросов UI в фоне. Проверьте фоновые задания через `adb shell dumpsys jobscheduler` и статистику через `adb shell dumpsys batterystats app.uzbekingvpn`.
- Проверьте размер APK через APK Analyzer, наличие нужной ABI и JNI, отсутствие утечки URL, UUID, токенов и конфигов через logcat в release. Проверьте лицензии используемых нативных компонентов и требования магазина к VPN, foreground service и раскрытию обработки данных. Статический анализ и тесты Dart не заменяют эти проверки.
