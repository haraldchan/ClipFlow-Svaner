/**
 * @param {signal} settingSignal 
 * @param {signal} profiles 
 */
PMN_Settings(settingSignal, profiles) {
    if (WinExist("PMN Settings")) {
        WinActivate("PMN Settings")
        return
    }

    Win := Svaner({
        gui: {
            title: "PMN Settings"
        },
        font: {
            name: "微软雅黑"
        },
        events: {
            close: handleWinClose,
        }
    })

    handleWinClose(*) {
        if (!Win["export-btn"].Enabled && Win["progress"].Value > 1) {
            Msgbox("旅客信息导出中, 请勿关闭此窗口", POPUP_TITLE, "4096 T1 iconi")
            return true
        }

        if (Win["ocr-verify"].Text == "服务搜寻中...") {
            MsgBox("证件通服务搜寻中，请勿关闭此窗口", POPUP_TITLE, "4096 T1 iconi")
            return true
        }

        profiles.effects.RemoveAt(profiles.effects.findIndex(e => e.effectFn.Name == "handleExportEnable"))

        Win.Destroy()
    }

    handleExportDirSelect(*) {
        Win.Opt("+OwnDialogs")
        selected := FileSelect("D",, "请选择导出文件夹")
        if (!selected) {
            return
        }

        Win["export-dest"].Value := selected
    }

    handleOcrSaveUpdate(ctrl, _) => CONFIG.write(["ocr-reader", ctrl.Name], ctrl.Value)

    handleOcrSaveDirSelect(ctrl, _) {
        maker := ctrl.Name.split("-")[1]

        Win.Opt("+OwnDialogs")
        selected := FileSelect("D",, "请选择 OCR 缓存图片路路径")
        if (!selected) {
            return
        }

        Win[maker "-save-dir"].Value := selected
        CONFIG.write(["ocr-reader", maker "-save-dir"], selected)
    }

    handleEnableOcrVerification(ctrl, _) {
        if (ctrl.Value == false) {
            Win["defined-port"].Value := ""
            CONFIG.write(["ocr-reader", "ocr-verification"], false)
            CONFIG.write(["ocr-reader", "defined-port"], "")
            return
        }

        ctrl.Enabled := false
        Win["defined-port"].Enabled := false
        Win["defined-port"].Value := ""
        Win["ocr-verify"].Text := "服务搜寻中..."
        
        rsh := ReaderServiceHandler()
        rsh.findService()
        if (rsh.ws) {
            rsh.ws.Disconnect()
        }
        rsh := ""

        Win["defined-port"].Choose(
            ReaderServiceHandler.portsWithMakers.keys().filter(k => k != 0).findIndex(k => k == CONFIG.read(["ocr-reader", "defined-port"]))
        )

        ctrl.Enabled := true
        Win["defined-port"].Enabled := true
        Win["ocr-verify"].Text := "证件强制核对"
        
        portFound := CONFIG.read(["ocr-reader", "defined-port"]) != ""

        ctrl.Value := portFound
        CONFIG.write(["ocr-reader", "ocr-verification"], portFound)
        settingSignal.update("ocrVerification", portFound)
    }

    handleSaveDefinedPort(ctrl, _) {
        prevDefinedPort := CONFIG.read(["ocr-reader", "defined-port"])

        CONFIG.write(["ocr-reader", "defined-port"], ctrl.Text.split(":")[2])

        if (ctrl.Text.split(":")[2] != prevDefinedPort) {
            Win["ocr-verify"].Value := false
            CONFIG.write(["ocr-reader", "ocr-verification"], false)
        }
    }

    handleExportProfiles(*) {
        Win["export-btn"].Enabled := false

        exportDest := Win["export-dest"].Value
        PsbSheetExporter.export(profiles.value, exportDest, Win["progress"])
        
        Win["export-btn"].Enabled := true
        Win["progress"].Value := 0
    }

    onMount() {
        Win["ow"].Value := settingSignal.value["fillOverwrite"]
        
        effect(profiles, handleExportEnable)
        handleExportEnable(curProfiles) {
            hasNoProfiles := !curProfiles.Length || (curProfiles.Length == 1 && curProfiles[1]["roomNum"] == "No Data")
            Win["export-gb"].Text := Format("旅客信息导出 (已读入: {})", hasNoProfiles ? 0 : curProfiles.Length)
            Win["export-btn"].Enabled := !hasNoProfiles
        }
        handleExportEnable(profiles.value)
    }

    render() {
        StackBox(Win,
            {
                name: "description-stackbox",
                font: { options: "bold" },
                groupbox: {
                    title: "使用说明",
                    options: "Section x10 w280 h130"
                }
            },
            () => [
                Win.AddText("xs10 yp+25 w260 h20", "F11`t`t- 重启 ClipFlow"),
                Win.AddText("xs10 yp+20 w260 h20", "点击房号 | F2`t- 修改房号"),
                Win.AddText("xs10 yp+20 w260 h20", "鼠标右键`t- 显示详细信息"),
                Win.AddText("xs10 yp+20 w260 h20", "双击信息`t- (普通模式) 复制证件号码"),
                Win.AddText("xs10 yp+20 w260 h20", "`t`t- (瀑流模式) 标记为主 Profile"),
            ]
        )
        StackBox(Win, 
            {
                name: "hotkeys-stackbox",
                font: { options: "bold" },
                groupbox: {
                    title: "快捷键",
                    options: "Section x10 w280 h150"
                }
            },
            () => [
                Win.AddText("xs10 yp+25 w260 h20", "Alt+左/右`t- 日期搜索翻页"),
                Win.AddText("xs10 yp+20 w260 h20", "Alt+上/下`t- 增减搜索时间"),
                Win.AddText("xs10 yp+20 w260 h20", "Alt+F`t`t- 搜索框"),
                Win.AddText("xs10 yp+20 w260 h20", "Alt+R`t`t- 根据条件搜索"),
                Win.AddText("xs10 yp+20 w260 h20", "Alt+A`t`t- (瀑流模式下)全选搜索结果"),
                Win.AddText("xs10 yp+20 w260 h20", "Enter`t`t- 填入信息到Profile"),
            ]
        )
        StackBox(Win, 
            {
                name: "setting-options-stackbox",
                font: { options: "bold" },
                groupbox: {
                    title: "设置选项",
                    options: "Section x10 w280 h55"
                }
            },
            () => [
                Win.AddCheckbox("vow xs10 yp+25 w260 h20", "默认覆盖填入（直接在原 Profile 修改）")
                   .onClick((ctrl, _) => settingSignal.update("fillOverwrite", ctrl.value))
            ]
        )
        StackBox(Win, 
            {
                name: "ocr-verification-stackbox",
                font: { options: "bold" },
                groupbox: {
                    title: "OCR 复核选项",
                    options: "Section x10 w280 h170"
                }
            },
            () => [
                Win.AddCheckbox("vocr-verify xs10 yp+25 w100 h20 " (CONFIG.read(["ocr-reader", "ocr-verification"]) == true ? "Checked" : ""), "证件强制核对")
                   .onClick(handleEnableOcrVerification),
                Win.AddDDL(
                    "vdefined-port x+10 w150 " . 
                    "Choose" (
                        CONFIG.read(["ocr-reader", "defined-port"]) 
                            ? ReaderServiceHandler.portsWithMakers.keys().filter(k => k != 0).findIndex(k => k == CONFIG.read(["ocr-reader", "defined-port"]))
                            : ""
                        ), 
                    ReaderServiceHandler.portsWithMakers.entries().filter(e => e[1] != 0).map(e => e[2] ":" e[1])
                ).onChange(handleSaveDefinedPort),
                ; ocr paths
                Win.AddText("xs10 yp+30 w260 0x10 0x200", "divider"),
                Win.AddText("xs10 yp+10 w80 h20", "OCR 图片路径").SetFont("bold"),
                ; KL
                Win.AddText("xs10 yp+25 w30 h20 0x200", "科蓝"),
                Win.AddEdit("vkl-save-dir x+5 w200 h20", CONFIG.read(["ocr-reader", "kl-save-dir"]))
                   .onChange(handleOcrSaveUpdate),
                Win.AddButton("vkl-save-dir-btn x+5 h20 w20","🗃️")
                   .onClick(handleOcrSaveDirSelect),
                ; Wintone
                Win.AddText("xs10 yp+25 w30 h20 0x200", "文通"),
                Win.AddEdit("vwt-save-dir x+5 w200 h20", CONFIG.read(["ocr-reader", "wt-save-dir"]))
                   .onChange(handleOcrSaveUpdate),
                Win.AddButton("vwt-save-dir-btn x+5 h20 w20","🗃️")
                   .onClick(handleOcrSaveDirSelect),
                ; Xiongdi
                Win.AddText("xs10 yp+25 w30 h20 0x200", "雄帝"),
                Win.AddEdit("x+5 w225 h20 ReadOnly", A_Temp "\xiongdi-save-white.jpg"),

            ]
        )
        StackBox(Win, 
            {
                name: "export-stackbox",
                font: { options: "bold" },
                groupbox: {
                    title: Format("旅客信息导出 (已读入: {})", profiles.value.Length),
                    options: "vexport-gb Section x10 w280 h75"
                }
            },
            () => [
                Win.AddEdit("vexport-dest xs10 yp+25 w100 h20 ReadOnly", A_Desktop),
                Win.AddButton("x+10 w70 h20", "导出至...").onClick(handleExportDirSelect),
                Win.AddButton("vexport-btn x+10 w70 h20", "开始导出").onClick(handleExportProfiles),
                Win.AddProgress("vprogress xs10 yp+30 w260 h10 c4592D8 BackgroundD6DEE8 " . Format("range1-{}", profiles.value.Length || 1))
            ]
        )
    }

    return (
        render(),
        onMount(),
        Win.Show()
    )
}