# PnP Device Cleanup for Windows

[中文](#中文) | [English](#english) | [Releases](https://github.com/LamyFlu/pnp-device-cleanup/releases)

## 中文

PnP Device Cleanup 是一套適用於 Windows 的圖形化 PowerShell 工具，用來掃描、檢視及移除目前未連接（non-present）的隨插即用裝置。

Windows 可能保留曾經連接過、但目前未出現在系統中的裝置實例，例如 USB 裝置、網路介面卡、藍牙裝置或虛擬裝置。這些項目通常不會造成問題，但在測試、硬體更換或疑難排解時，使用者可能需要檢視或移除不再需要的項目。

### 功能

- 圖形化操作介面。
- 可透過右上角按鈕切換中文與英文介面。
- 掃描目前未連接的 PnP 裝置。
- 依裝置類別分組，例如網路介面卡、藍牙及 USB。
- 可展開或收合各個分類。
- 可個別勾選裝置，或使用「全選／取消全選」。
- 掃描完成後預設選取所有找到的裝置，仍可取消不想移除的項目。
- 使用 Windows 內建的 `pnputil /remove-device` 移除選取的裝置實例。
- 顯示處理成功與失敗的數量，完成後自動重新掃描。
- 啟動時自動要求系統管理員權限。

### 重要說明

- 本工具只掃描 `Get-PnpDevice` 回報為目前不存在的裝置，不會將目前連接中的裝置列入清單。
- 移除裝置實例與刪除驅動程式套件是不同的操作。本工具不會呼叫 `pnputil /delete-driver`，因此不會主動從 Windows Driver Store 刪除 INF 驅動程式套件。
- 裝置日後重新連接時，Windows 可能從 Driver Store、Windows Update 或其他來源重新安裝驅動程式；是否能自動恢復取決於驅動程式及系統環境，因此不保證立即可用。
- 未連接的裝置通常不需要清除。若系統運作正常，可以保留這些項目。
- 按下「刪除已選項目」後會立即開始處理，不會再次顯示確認視窗。請只選取確定不再需要的裝置。
- 某些變更可能需要重新啟動 Windows 才會完全生效。

### 使用方式

1. 從 [Releases](https://github.com/LamyFlu/pnp-device-cleanup/releases/latest) 下載最新版本的 EXE，也可以使用 [`src/Ghost Devices.PS1`](src/Ghost%20Devices.PS1)。
2. 開啟程式並接受 Windows 的系統管理員權限提示。
3. 按下「掃描裝置」。
4. 展開分類並勾選要移除的裝置。
5. 按下「刪除已選項目」。

### 系統需求

- Windows 10 版本 2004 或更新版本，或 Windows 11。
- 使用 PowerShell 原始碼時需要 Windows PowerShell 5.1 或更新版本。
- 系統管理員權限。

### 專案目錄

```text
.
├── assets/    圖示及專案素材
├── src/       PowerShell 原始碼
├── LICENSE    MIT License
└── README.md  專案說明
```

編譯完成的 EXE 統一放在 [GitHub Releases](https://github.com/LamyFlu/pnp-device-cleanup/releases)，不存放於主分支。

---

## English

PnP Device Cleanup is a graphical PowerShell utility for Windows that scans, displays, and removes Plug and Play devices that are currently non-present.

Windows may retain device instances for hardware or virtual devices that were previously connected but are not currently present, such as USB devices, network adapters, Bluetooth devices, and virtual devices. These entries are generally harmless, but reviewing or removing selected entries can be useful during testing, hardware replacement, or troubleshooting.

### Features

- Graphical user interface.
- Chinese and English interface selectable from the button in the upper-right corner.
- Scans for currently non-present PnP devices.
- Groups results by device class, such as network adapters, Bluetooth, and USB.
- Expandable and collapsible device categories.
- Individual device selection with a Select All / Clear All toggle.
- Selects all detected devices by default after scanning; unwanted items can still be cleared individually.
- Removes selected device instances with the built-in Windows `pnputil /remove-device` command.
- Reports successful and failed operations, then scans again when processing finishes.
- Requests administrator privileges automatically at startup.

### Important notes

- The tool lists only devices reported as non-present by `Get-PnpDevice`; currently connected devices are not included.
- Removing a device instance is different from deleting a driver package. This tool does not call `pnputil /delete-driver`, so it does not intentionally delete INF driver packages from the Windows Driver Store.
- If a device is connected again, Windows may reinstall its driver from the Driver Store, Windows Update, or another source. Automatic or immediate recovery is not guaranteed and depends on driver availability and system configuration.
- Non-present devices usually do not need to be removed. If the system is working normally, leaving them in place is a reasonable option.
- Processing starts immediately after clicking **Remove selected items**; there is no additional confirmation dialog. Select only devices you recognize and no longer need.
- Some changes may require a Windows restart to take full effect.

### Usage

1. Download the latest EXE from [Releases](https://github.com/LamyFlu/pnp-device-cleanup/releases/latest). Alternatively, use [`src/Ghost Devices.PS1`](src/Ghost%20Devices.PS1).
2. Open the application and accept the Windows administrator privilege prompt.
3. Select **Scan devices**.
4. Expand the categories and select the devices to remove.
5. Select **Remove selected items**.

### Requirements

- Windows 10 version 2004 or later, or Windows 11.
- Windows PowerShell 5.1 or later when running the PowerShell source.
- Administrator privileges.

### Repository layout

```text
.
├── assets/    Icons and project assets
├── src/       PowerShell source
├── LICENSE    MIT License
└── README.md  Project documentation
```

Compiled executables are distributed through [GitHub Releases](https://github.com/LamyFlu/pnp-device-cleanup/releases) and are not stored on the main branch.

## References

- [Viewing hidden and non-present devices — Microsoft Learn](https://learn.microsoft.com/windows-hardware/drivers/install/viewing-hidden-devices)
- [PnPUtil command syntax — Microsoft Learn](https://learn.microsoft.com/windows-hardware/drivers/devtest/pnputil-command-syntax)
- [How devices and driver packages are uninstalled — Microsoft Learn](https://learn.microsoft.com/windows-hardware/drivers/install/how-devices-and-driver-packages-are-uninstalled)

## AI-assisted development / AI 輔助開發

This project was developed with assistance from AI tools. The project owner reviewed and directed the implementation. Users should review the source code and evaluate the risks before running system-management operations.

本專案使用 AI 工具協助開發，並由專案擁有者審閱及指導實作。執行系統管理操作前，使用者仍應自行檢視原始碼並評估相關風險。

## License / 授權

This project is licensed under the [MIT License](LICENSE).

本專案採用 [MIT License](LICENSE) 授權。
