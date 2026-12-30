# Установщик Windows

`PivnayaDerevnya.iss` — сценарий Inno Setup 6.2+ для «Пивной деревни» 1.0.1.

Установщик кладёт игру в `%LOCALAPPDATA%\Programs\PivnayaDerevnya` (без запроса
прав администратора), создаёт ярлыки в меню «Пуск» и на рабочем столе, добавляет
удаление через «Приложения и возможности». Вместе с игрой устанавливаются README,
CHANGELOG и VERSION.

Сборка из корня проекта:

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_windows_release.ps1
```

Скрипт запускает импорт Godot, экспорт Windows-версии и компиляцию Inno Setup.
Результаты: `build/windows/PivnayaDerevnya.exe` и
`dist/PivnayaDerevnya_Setup_v1.0.1.exe`.

Для сборки нужны Godot 4.8 с установленными export templates для Windows и
Inno Setup 6.2+ (`ISCC.exe`). Пути можно задать через `GODOT_CONSOLE` и `ISCC`.

Установщик не подписан сертификатом: при первом запуске Windows SmartScreen может
показать предупреждение «Неизвестный издатель».
