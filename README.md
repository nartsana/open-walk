# Open Walk

Бесплатное приложение для ходьбы: без рекламы, регистрации, подписок и слежки.
Языки: русский, английский, арабский (с письмом справа налево).

**Ранняя версия.** Пока работают интерфейс, настройки, дневная цель и таймер.
GPS, шаги, карта и история ещё не готовы, см. [PROGRESS.md](PROGRESS.md).

## Установка на Android

Откройте раздел **Releases**, скачайте `open-walk.apk` и разрешите установку из этого источника.

## Сборка

Нужен Flutter (канал stable).

```
flutter create --platforms=android --org com.nartsana --project-name open_walk .
flutter pub get
flutter gen-l10n
flutter test
flutter build apk --release
```

GitHub Actions делает то же самое при каждом изменении в `main`.

## Устройство

- `lib/core`: логика (прогулка, цель, настройки, форматирование), покрыта тестами
- `lib/features`: экраны
- `lib/l10n`: переводы

Состояние хранится в стандартных `ChangeNotifier`, без сторонних библиотек.

## Лицензия

MIT
