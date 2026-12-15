# Контекст и правила работы для Антигравити (MacRay)

## Область работы и общее ядро
- Работай **только** в `/Users/kemalpasaoglu/Documents/MacRay`.
- Проект `LaraTravel` **не затрагивай**.
- `MacRayCore` — общее ядро для **macOS** и **iOS**: при правках в `Sources/MacRayCore/` следи за кросс-платформенной совместимостью и коммить изменения ядра перед сборкой iOS.

## Текущее состояние (на 2026-12-15)
- Тесты: `39` тестов в `5` сьютах проходят (`** TEST SUCCEEDED **`).
- Завершена логика деактивации, фокуса и ухода на задний план в `FloatingOverlays.swift` / `MenuBarPopoverView.swift`:
  - Незакреплённый `NSPopover` (включая открытые внутри него Настройки) корректно закрывается при потере фокуса или клике вне окна (с сохранением введённого текста и результата в `MacRayAppState`, и защитой модальных `NSOpenPanel`/`NSSavePanel`).
  - Откреплённое/развёрнутое окно (`floatingPanel` / `⌘⇧F`) без булавки работает на уровне `.normal` и естественно уходит на задний план за активные приложения, а с включённой булавкой (`isTranslatorPinned`) удерживается поверх окон (`.floating`).

## Хрупкие узлы (что легко сломать)
- **Фокус, поповер и настройки (`Sources/MacRayApp/UI/FloatingOverlays.swift`, `MenuBarPopoverView.swift`):** `shouldHoldPopoverOpen`, `syncPopoverBehavior`, `isShowingSettingsInWindow`, `showOnboarding` и откреплённое окно (`floatingPanel` / `expandToggle`).
- **Перехват событий и вставка (`Sources/MacRayCore/Services/EventTapService.swift`, `InlineSelectionReplacer.swift`, `SecureInputGuard.swift`):** `CGEventTap`, защита полей паролей, буфер обмена и доступность (`Accessibility`).
- **Перевод и раскладки (`Sources/MacRayCore/Services/TranslationRouterService.swift`, `KeyboardLayoutMapper.swift`, `TextTransformEngine.swift`):** маршрутизация провайдеров, фолбэк на Apple Offline, короткие слова и смешанный текст (EN/RU).

## Обязательный цикл после пакета правок
1. Посмотреть `git status -s` и `git diff --stat`.
2. Внести связку изменений пакетом.
3. Прогнать тесты:
   `xcodebuild test -project MacRay.xcodeproj -scheme MacRay -destination "platform=macOS,arch=arm64"`
4. Убедиться, что все тесты проходят, и кратко перечислить затронутые файлы и риски.
