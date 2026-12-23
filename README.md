# Win10 Workbench

Win10 Workbench настраивает рабочий стол и приложения в Windows. С версии 0.1.4 установщик не проверяет версию, сборку или тип выпуска Windows. У WinGet, Seelen UI, Rainmeter и ExplorerBlurMica остаются собственные требования к системе. Совместимость со всеми версиями Windows не проверена.

| Профиль | Оформление | Программы через WinGet |
| --- | --- | --- |
| Aurora | Тёмная тема Seelen UI, три виджета и эффект Acrylic в Проводнике на x64 | Seelen UI, Terminal, 7-Zip, Rainmeter |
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

Скрипт копирует тему в профиль текущего пользователя, запускает Seelen UI при необходимости и активирует Aurora Glass через `slu resource load theme`. Верхняя панель прозрачная между отдельными тёмными блоками. Если верхняя панель или компактный док отключены в вашей конфигурации, включите их в Seelen. Для запуска Seelen нужны Edge и WebView2 Runtime.

Для отката отключите Aurora Glass в настройках Seelen и запустите Restore для настроек Windows.

### Виджеты Rainmeter

Скачайте [Install-Aurora.ps1 из последнего релиза](https://github.com/rubick-mainer/win10-workbench/releases/latest) и откройте PowerShell в папке загрузки. Команда `.\Install-Aurora.ps1` устанавливает всю Aurora. Если она уже установлена, добавьте только [Rainmeter](https://www.rainmeter.net/) и виджеты одной командой.

```powershell
.\Install-Aurora.ps1 -Mode InstallWidgets
```

Справа появятся три отдельные полупрозрачные графитовые панели. Перетаскивайте их мышью. Rainmeter запоминает положение каждой.

| Виджет | Что показывает |
| --- | --- |
| Clock | Часы в формате 24 часа, кольцо секунд, день недели на русском и дата |
| System | Загрузка процессора, занятая оперативная память и заполнение системного диска |
| Network | Скорости приёма и отдачи в байтах в секунду с автоматическим выбором единиц и графиком |

Установщик использует локальные показатели Windows. Виджеты встроены в скрипт, им не нужны отдельные плагины, аккаунты или ключи API. При первой установке на x64 WinGet устанавливает Rainmeter с автозапуском. Если Rainmeter уже есть, скрипт сохраняет его настройки автозапуска. Для переносной версии сначала запустите её.

Скрипт размещает файлы в папке `WorkbenchAurora` внутри каталога скинов Rainmeter, обычно `Документы\Rainmeter\Skins`. Перед заменой изменённого INI рядом сохраняется копия с расширением `.bak`. При первом создании профиля Rainmeter скрипт скрывает стартовые панели illustro после активации Aurora. В существующем профиле остальные скины остаются включёнными.

- Скрыть три панели без удаления Rainmeter можно командой `.\Install-Aurora.ps1 -Mode HideWidgets`. Для возврата выполните `-Mode InstallWidgets`.
- К полной установке можно добавить `-SkipWidgets`, чтобы оставить Rainmeter без изменений. Режим `-ThemeOnly` также пропускает этот шаг.
- В исходном скрипте `Install-Win10Workbench.ps1` доступны те же режимы. Режим `Restore` восстанавливает только параметры Windows.

### ExplorerBlurMica для Windows x64

При установке Aurora скрипт скачивает [ExplorerBlurMica 2.1.0 от Maplespe](https://github.com/Maplespe/ExplorerBlurMica/releases/tag/2.1.0), проверяет SHA-256 архива и DLL и регистрирует расширение Проводника для всех пользователей. Подтвердите запрос UAC и заново откройте окна Проводника. В тёмном режиме используется графитовый фон Acrylic. На ARM64 этот шаг пропускается. Для установки Aurora без расширения добавьте `-SkipExplorerBlur`.

Если Aurora уже установлена, достаточно скачать [Install-Aurora.ps1 из релиза](https://github.com/rubick-mainer/win10-workbench/releases/latest) и выполнить из папки загрузки одну команду в 64-разрядном PowerShell.

```powershell
.\Install-Aurora.ps1 -Mode InstallBlur
```

Команда `.\Install-Aurora.ps1 -Mode RemoveBlur` отключает расширение Workbench для всех пользователей. Файлы остаются в `%ProgramFiles%\Win10Workbench\ExplorerBlurMica-2.1.0` для повторного включения. Оба режима есть и у `Install-Win10Workbench.ps1`. Режим `Restore` относится к настройкам Windows текущего пользователя. Если Проводник аварийно завершается, удерживайте Esc при его открытии и выполните `-Mode RemoveBlur`.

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
