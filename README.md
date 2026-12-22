# Win10 Workbench

Настройка рабочего стола и приложений поверх Windows 10 22H2, сборка 19045. Рабочее имя проекта — Win10 Workbench.

| Профиль | Оформление | Программы через WinGet |
| --- | --- | --- |
| Aurora | Тёмное оформление Windows и Seelen UI. Верхняя панель и нижний док после настройки. | Seelen UI, Terminal, 7-Zip |
| Workshop | Тёмные окна и панель задач, прозрачность, расширения файлов, «Этот компьютер» при открытии Проводника | Terminal, PowerToys, 7-Zip, Everything, Notepad++ |
| Midnight | Тёмное оформление с теми же настройками Проводника | Terminal, 7-Zip |
| Classic | Светлые окна и панель задач без прозрачности, расширения файлов, «Этот компьютер» | Open-Shell, 7-Zip, Notepad++ |

Для установки PowerToys требуется 64-разрядная Windows (x64 или ARM64). В Classic Open-Shell предлагает собственное меню «Пуск». В Workshop зоны окон и поиск PowerToys настраиваются в приложении после установки.

## Запуск

Распакуйте архив. Откройте Windows PowerShell 5.1 от своей обычной учётной записи в папке проекта. При блокировке скачанного файла после просмотра кода выберите **Свойства → Разблокировать** для самого скрипта. Если на ПК действует организационная политика, используйте разрешённый способ запуска.

```powershell
.\Install-Win10Workbench.ps1 -Profile Workshop
.\Install-Win10Workbench.ps1 -Mode Apply -Profile Workshop
```

Первая команда показывает план. Вторая применяет изменения к текущему профилю и устанавливает приложения. WinGet поставляется с [Microsoft App Installer](https://apps.microsoft.com/detail/9nblggh4nns1). Для приложений могут появиться окна установщика, запросы UAC и условия установки. Программы идут из источника `winget` по точным идентификаторам. Повторный запуск пропускает обновление установленных пакетов. Чтобы применить только оформление и настройки Проводника, добавьте `-ThemeOnly`. Выйдите из Windows и войдите снова для обновления интерфейса.

## Aurora — верхняя панель и док

Ryoku объединяет панель, док, виджеты и лаунчер в общей оболочке. Его палитра может подстраиваться под обои. В Aurora используется своя графитовая тема с акцентом из параметров Windows. [Оригинальный Ryoku](https://github.com/Ryoku-dev/ryoku) · [Документация Seelen UI](https://github.com/eythaann/Seelen-UI/blob/master/documentation/theme-guidelines.md)

```powershell
.\Install-Win10Workbench.ps1 -Profile Aurora
.\Install-Win10Workbench.ps1 -Mode Apply -Profile Aurora
```

1. Запустите Seelen UI из меню «Пуск». Нужны Windows x64 или ARM64, Edge и WebView2 Runtime. Если на системе отсутствует WebView2, установите его с сайта Microsoft или скачайте обычный `setup.exe` из релизов Seelen, где рантайм входит в комплект. [Seelen UI](https://github.com/eythaann/Seelen-UI#installation)
2. В настройках Seelen включите верхнюю панель и нижний док с компактной шириной по содержимому. Оставьте часы, сеть, звук и рабочие столы на панели. Закрепите часто используемые приложения в доке.
3. Тема лежит в `themes/aurora-glass`. После первого запуска Seelen поместите папку `aurora-glass` в `%APPDATA%\com.seelen.seelen-ui\themes` и после перезапуска приложения выберите **Aurora Glass** в настройках тем. Формат и способ установки локальных ресурсов описаны в документации. Если тема конфликтует с другими установленными темами Seelen, отключите их на время проверки. [Руководство по ресурсам](https://github.com/eythaann/Seelen-UI/blob/master/documentation/resource-guidelines.md)
4. Подберите обои и цвет в **Параметры → Персонализация → Цвета**. Aurora Glass использует цвет акцента Windows для отклика на наведение и индикатора активного приложения. Менеджер раскладки окон можно включить в Seelen, если нужен режим с тайлами в духе Ryoku.

Для отката закройте Seelen UI и отключите его автозапуск, если он включён. Снимите тему в настройках Seelen, затем запустите Restore для настроек Windows.

| Альтернатива | Когда подходит |
| --- | --- |
| [Winstep Nexus](https://winstep.net/nexus.asp) | Нижний док с анимациями, когда верхняя панель и тайлинг не нужны. |
| [GlazeWM](https://github.com/glzr-io/glazewm) + [Zebar](https://github.com/glzr-io/zebar) | Раскладка окон с клавиатуры и программируемая панель. По подходу ближе к Hyprland и niri. |

## Восстановление на давно используемой системе

Чтобы посмотреть свободное место на дисках и список записей автозагрузки:

```powershell
.\Install-Win10Workbench.ps1 -Mode Audit
```

При ошибках системных компонентов откройте Windows PowerShell от администратора и выполните:

```powershell
.\Install-Win10Workbench.ps1 -Mode Repair
```

Режим запускает DISM /RestoreHealth, затем SFC /scannow. DISM может потребовать Windows Update либо совместимый источник восстановления. Проверка системных файлов и настройка пользовательского профиля запускаются отдельно. Для разбора автозагрузки можно использовать раздел «Автозагрузка» Диспетчера задач, для освобождения места — «Память» в параметрах Windows.

## Откат оформления

```powershell
.\Install-Win10Workbench.ps1 -Mode Restore
```

Скрипт сохраняет исходные значения изменяемых параметров в `%LOCALAPPDATA%\Win10Workbench` до первой записи. Restore возвращает эти значения и удаляет резервную копию после успешного восстановления. Это откат настроек текущего пользователя. Программы, установленные через WinGet, удаляются отдельно через «Приложения и возможности». Для смены меню «Пуск» после Classic настройте или удалите Open-Shell отдельно.

## Изученные проекты

| Проект | Что даёт |
| --- | --- |
| [Sophia Script](https://github.com/farag2/Sophia-Script-for-Windows/releases) | Большой каталог PowerShell-настроек. В релизах выделены архивы под разные выпуски Windows. |
| [SharleneHK/Windows-10-Sophia-Script](https://github.com/SharleneHK/Windows-10-Sophia-Script) | Форк Sophia Script. Для выбора версии сверяйте релизы и требования upstream. |
| [WinUtil](https://winutil.christitus.com/guides/getting-started/) | Программы, пресеты и инструменты восстановления. Текущая документация указывает Windows 11. |
| [AtlasOS](https://github.com/Atlas-OS/Atlas), [ReviOS](https://github.com/meetrevision/playbook) | Системные playbook для глубокой модификации Windows. Требования зависят от релиза. |
| [Open-Shell](https://github.com/Open-Shell/Open-Shell-Menu) | Продолжение Classic Shell, включено в профиль Classic. |
| [Rainmeter](https://docs.rainmeter.net/manual/installing-rainmeter/) | Виджеты и скины рабочего стола. Подходит для отдельного слоя оформления. |
| [PowerToys](https://github.com/microsoft/PowerToys) | FancyZones, PowerToys Run и другие инструменты, включены в Workshop. |

Стандартная поддержка Windows 10 Home и Pro завершилась 14 октября 2025 года. Потребительская программа ESU действовала до 13 октября 2026 года. Для коммерческих лицензий и LTSC сроки отличаются. [Документация Microsoft](https://www.microsoft.com/windows/extended-security-updates).
