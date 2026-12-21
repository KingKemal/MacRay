# Контекст и правила работы для Антигравити (MacRay)

## Область работы и общее ядро
- Работай **только** в `/Users/kemalpasaoglu/Documents/MacRay` (и каталоге сайта GitHub Pages `docs/` внутри него).
- Проект `LaraTravel` **категорически не затрагивай**.
- `MacRayCore` (`Sources/MacRayCore/` и локальный пакет `../MacRayCore`) — общее кросс-платформенное ядро для **macOS** (`MacRay`) и **iOS** (`MacRay Mobile`). Не добавляй AppKit-зависимости в кросс-платформенные модели `Sources/MacRayCore/`, а перед сборкой iOS синхронизируй изменения ядра с `../MacRayCore`.

## Актуальный статус релиза (v2.4.0, build 49 — 2026-12-21)
- Единая версия приложения, `AppUpdateConfig`, `CHANGELOG.md`, `docs/changelog.json`, `docs/changelog-data.js` и сайта GitHub Pages: **`v2.4.0 (49)`**.
- Языки интерфейса и сайта: мгновенное переключение **`RU / EN / TH`** (и `System` в приложении) без перезапуска.
- Дизайн-система: `MacRayButtonStyles.swift` (`Primary`, `Secondary`, `Destructive`, `Chip / Segmented`, `IconButton`), `SettingsCard` на **6 вкладках** (`Перевод и ИИ`, `Раскладка`, `Шорткаты`, `Система`, `Логи и синк`, `Об авторе`), смягчённая светлая (`#F2F4F9` / `#FBFAFE`) и тёмная (`#161822` / `#1E1C26`) темы Liquid Glass, чёткий векторный значок `isTemplate = true` в строке меню.
- Тоны и шорткаты: ровно **3 тона** (`casual`, `neutral`, `polite` с миграцией `business → polite`) + **3 чипа доработки** (`shorter`, `simpler`, `fix`); **5 активных глобальных шорткатов** (`⌥T`, `⌥⇧T`, `⌥Space`, `⌃⌥C`, `⌃⌥D`) с детекцией дублей и системных конфликтов macOS.
- Окна и инлайн-панель: политика фокуса/деактивации `TranslatorWindowFocusPolicy` и защита от «осиротевшей» инлайн-панели `InlineOverlayDismissPolicy` покрыты регрессионными юнит-тестами.

## Хрупкие узлы (что легко сломать)
- **Фокус, поповер и настройки (`FloatingOverlays.swift`, `MenuBarPopoverView.swift`, `TranslatorWindowFocusPolicy`):** не устанавливай `NSApp.appearance = .darkAqua` глобально (иначе значок статус-бара бледнеет на светлом меню-баре macOS); сохраняй один корневой `NSHostingController` и сброс `isShowingSettingsInWindow` при деактивации незакреплённого окна.
- **Инлайн-панель и замена выделения (`InlineSelectionBarPanel.swift`, `InlineSelectionReplacer.swift`, `SecureInputGuard.swift`):** защита полей паролей, снапшот буфера обмена с `TransientType` и автозакрытие при потере фокуса целевого приложения.
- **Версионирование (`AppUpdateConfig.swift`, `MacRay.xcodeproj`, `CHANGELOG.md`, `docs/changelog.json`, `docs/changelog-data.js`):** обновляй версию и build синхронно во всех источниках (консистентность проверяется юнит-тестами).

## Обязательный цикл после пакета правок
1. Проверить `git status -s` и `git diff --stat`.
2. Прогнать тесты:
   `xcodebuild test -project MacRay.xcodeproj -scheme MacRay -destination "platform=macOS,arch=arm64"`
3. Проверить чистую Release-сборку (`0` ошибок и `0` предупреждений Swift):
   `xcodebuild build -project MacRay.xcodeproj -scheme MacRay -configuration Release -destination "platform=macOS,arch=arm64"`
