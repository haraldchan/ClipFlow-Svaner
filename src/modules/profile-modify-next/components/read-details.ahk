/**
 * 
 * @param {Map} readGuest 
 * @param {String} origPic
 * @param {()=>Datebase} db
 */
ReadDetails(readGuest, origPic, db, ocrReadGuest := "") {
    winTitle := "证件信息"

    Win := Svaner({
        gui: {
            options: "+AlwaysOnTop",
            title: winTitle
        },
        font: {
            name: "微软雅黑"
        },
    })
    Win.gui.BackColor := "0xF9F9F9"

    timeoutCount := 0
    TIMEOUT_MAX_SECOND := 60

    detectWindowIsActive(*) {
        timeoutCount := !WinActive(Win.gui.Hwnd) ? timeoutCount + 1 : 0

        if (timeoutCount >= TIMEOUT_MAX_SECOND) {
            SetTimer(, 0)
            Win.Destroy()
        }
    }

    handleClose(updateList := true) {
        if (updateList) {
            ProfileModifyNext.handleListUpdate()
        }
        
        SetTimer(detectWindowIsActive, 0)
        Win.Destroy()
    }

    handleProfileUpdate(ctrl, _) {
        newValue := ctrl is Gui.DateTime ? ctrl.Value : ctrl.Text
        if (ctrl.Name == "birthday") {
            newValue := FormatTime(newValue, "yyyy-MM-dd")
        }

        if (readGuest["guestType"] == "港澳台旅客" && ctrl.name == "addr") {
            readGuest["region"] := ctrl.Text
        }
        else {
            readGuest[ctrl.Name.toCase("camel")] := newValue
        }
    }

    fullCountryList := PMN_FillIn.dict.iso3661List.map(item => item["nameCN"] "/" item["alpha3"])
    countryList := signal(fullCountryList)
    handleCountrySelect(ctrl, _) {
        if (!ctrl.Text) {
            countryList.reset()
            return
        }

        matchedList := fullCountryList.filter(orderType => orderType.includes(ctrl.Text.toUpper()))
        if (!matchedList.Length) {
            countryList.reset()
            return
        }
        else {
            countryList.set(matchedList)
        }

        for (country in countryList.value) {
            if (country.includes(ctrl.Text.toUpper())) {
                ctrl.Text := country
                ctrl.Focus()
                if (!ctrl.Text) {
                    return
                }

                if (countryList.value.Length > 1) {
                    ControlShowDropDown(ctrl)
                }
                break
            }
        }

        readGuest["country"] := readGuest["addr"] := ctrl.Text.split("/")[1]
    }

    handleProfileNameUpdate(ctrl, _) {
        readGuest[ctrl.Name.toCase("camel")] := ctrl.Text
        if (readGuest["guestType"] == "国外旅客") {
            Win["name"].Value := readGuest["name"] := readGuest["nameLast"] . ", " . readGuest["nameFirst"]
        }
    }

    guestTypes := ["内地旅客", "港澳台旅客", "国外旅客"]
    handleReCastGuestType(ctrl, _) {
        guestProfile := Map()
        switch (ctrl.Text) {
            case "内地旅客":
                guestProfile := ProfileMainlandMap
            case "港澳台旅客":
                guestProfile := ProfileHkMoTwMap
            case "国外旅客":
                guestProfile := ProfileAbroadMap
        }

        for (key, val in readGuest) {
            guestProfile[key] := val
        }
        guestProfile["guestType"] := ctrl.Text
        guestProfile["regTime"] := A_Now
        guestProfile.rawText := readGuest.rawText

        ReadDetails(guestProfile, origPic, db)

        handleClose(false)
    }

    handleSave(*) {
        if (readGuest.has("guardianInfo") && readGuest["guardianInfo"].Capacity > 0) {
            for (key, val in readGuest["guardianInfo"]) {
                if (!val) {
                    MsgBox("未成年客人必须填写监护人相关信息", winTitle, "4096 icon!")
                    return
                }
            }
        }

        res := db().add(JSON.stringify(readGuest))
        if (res is Error) {
            MsgBox("添加旅客失败。`n`n错误信息：`n" . res.Message, winTitle, "4096 T1.5 icon!")
            return
        }

        ; isBirthday := readGuest["birthday"] == FormatTime(A_Now, "yyyy-MM-dd")
        ; MsgBox(
        ;     Format("已保存信息：{1}{2}", readGuest["name"], isBirthday ? "`n`n此客人今天生日！" : ""),
        ;     winTitle,
        ;     isBirthday ? "T3 iconi" : "T1.5 iconi"
        ; )

        ProfileModifyNext.copyIdPic(origPic, readGuest["name"], readGuest["roomNum"])

        handleClose()
    }

    handlePicRotate(ctrl, _) {
        prevPicPath := Win["id-pic"].Value

        GdiImage.Rotate(prevPicPath, ctrl.Name == "rt-left" ? 270 : 90)
        origPicOrientation := match(origPicOrientation, Map(
            "up", ctrl.Name == "rt-left" ? "left" : "right",
            "left", ctrl.Name == "rt-left" ? "down" : "up",
            "right", ctrl.Name == "rt-left" ? "up" : "down",
            "down", ctrl.Name == "rt-left" ? "right" : "left" 
        ))
        
        calcWidth := (origPicOrientation == "up" || origPicOrientation == "down") ? origPicWidth : (origPicHeight / (origPicWidth / origPicHeight))
        Win["id-pic"].GetPos(,, &prevPicWidth)
        Win["id-pic"].Move(,, calcWidth)
        Win["id-pic-gb"].Move(,, calcWidth + 40)


        Win.gui.GetPos(,, &curWindowWidth)
        Win["ocr-raw-text"].GetPos(,, &rawTextGbWidth)
        Win.gui.Move(,, curWindowWidth - (prevPicWidth + 40) + calcWidth + 40)

        Win["id-pic"].Value  := prevPicPath
    }

    handleRedoOcr(*) {
        Win.Hide()
        
        if (!ocrReadGuest) {
            ProfileModifyNext.showOcrResult(,, [origPic])
        }
        else {
            ocrReadGuest := OcrResultParser.parse(origPic)
            ReadDetails(readGuest, origPic, db, ocrReadGuest)
        }

        handleClose(false)
    }

    handleShowOcrRawText(ctrl, _) {
        isExpanded := ctrl.Text == "<<"
        ctrl.Text := isExpanded ? ">>" : "<<"
        Win["ocr-raw-text-gb"].Visible := !isExpanded
        Win["ocr-raw-text"].Visible := !isExpanded

        Win.gui.GetPos(,, &curWindowWidth)
        Win["ocr-raw-text-gb"].GetPos(,, &w)

        Win.gui.Move(,, isExpanded ? curWindowWidth - w : curWindowWidth + w)
        Win.components["id-pic-sb"].move(isExpanded ? -(w + 10) : +(w + 10))
    }

    origPicWidth := origPicHeight := 0
    origPicOrientation := "up"
    conflictKeys := []
    onMount() {
        Win.Show()
        Win.gui.GetPos(,, &winWidth)
        Win.gui.Move(,, winWidth + 40)

        Win["id-pic"].GetPos(,, &width, &height)
        ; adapt for mrz only
        if ((width / height) > 2.5) {
            prevWidth := width
            width := width / 2
            Win["id-pic"].Move(,,width)

            Win["read-detail-sb"].GetPos(,, &rdWidth)
            Win["id-pic"].GetPos(,, &idPicWidth)
            Win.gui.Move(,, rdWidth + idPicWidth + 100)
        }

        origPicWidth := width
        origPicHeight := height

        Win["id-pic-gb"].Move(,, width + 40)
        

        if (ocrReadGuest) {
            ignoreKeys := ["guardianInfo", "regTime", "tel", "tsId", "isMod", "roomNum", "region"]
            
            for (key, val in ocrReadGuest) {
                k := key
                if (ignoreKeys.find(ik => ik == k) || !readGuest.Has(k)) {
                    continue
                }

                if (val != readGuest[key]) {
                    try {
                        Win[ctrl => ctrl.Name == k.toCase("kebab")][1].SetFont("cRed")
                        Win[ctrl => ctrl.Name == k.toCase("kebab") "-label"][1].SetFont("cRed")
                        conflictKeys.Push(key)           
                    }
                }
            }

            Win["conflict-state"].Text := conflictKeys.Length 
                ? "[✘] 存在信息差异，请复核"
                : "[✔] 信息一致，可上传"

            Win["conflict-state"].SetFont(conflictKeys.Length ? "cRed" : "cGreen")

            if (conflictKeys.Length) {
                MsgBox("读取信息与 OCR 识别存在差异，请目视复核", POPUP_TITLE, "4096 icon!")
            }
        }
        
        SetTimer(detectWindowIsActive, 1000)
    }

    Win.defineDirectives(
        "@use:bold", ctrl => ctrl.SetFont("bold"),
        "@use:pd-label", "xs10 yp+30 w70 h22 0x200 @use:bold",
        "@use:pd-edit", "x+5 w150 h22",
    )

    defineStackboxHeight() {
        base := 320

        if (readGuest["guestType"] != "内地旅客") {
            base += 70
        }

        if (readGuest.has("guardianInfo") && ["guardianInfo"].Capacity > 0) {
            base += 110
        }

        return base
    }

    render() {
        StackBox(
            Win, 
            {
                font: {
                    name: "微软雅黑",
                    options: "s10 bold"
                },
                groupbox: {
                    title: "Profile 详情",
                    options: (
                        "Section vread-detail-sb x20 w245 " .
                        "h" . String(defineStackboxHeight()) " "
                    ),
                }
            },
            () => [
                ; room no.
                Win.AddText("@use:pd-label yp+24", "房号"),
                Win.AddEdit("vroom-num @use:pd-edit", readGuest["roomNum"]).onChange(handleProfileUpdate),
                ; name
                Win.AddText("@use:pd-label vname-label", "全名"),
                Win.AddEdit("vname @use:pd-edit", readGuest["name"]).onChange(handleProfileUpdate),
                readGuest["guestType"] != "内地旅客" && [
                    Win.AddText("@use:pd-label vname-last-label", "英文姓"),
                    Win.AddEdit("vname-last @use:pd-edit", readGuest["nameLast"]).onChange(handleProfileNameUpdate),
                    Win.AddText("@use:pd-label vname-first-label", "英文名"),
                    Win.AddEdit("vname-first @use:pd-edit", readGuest["nameFirst"]).onChange(handleProfileNameUpdate),
                ],
                ; gender
                Win.AddText("@use:pd-label vgender-label", "性别"),
                Win.AddDDL("vgender x+5 w150 Choose" (readGuest["gender"] == "男" ? 1 : 2), ["男", "女"]).onChange(handleProfileUpdate),
                ; guest type casting
                !ocrReadGuest && [
                    Win.AddText("@use:pd-label vguest-type-label", "旅客类型"),
                    Win.AddDDL("vguest-type x+5 w150 Choose" . (guestTypes.findIndex(g => g == readGuest["guestType"])), guestTypes).onChange(handleReCastGuestType)
                ],
                ; id type/num
                Win.AddText("@use:pd-label vid-type-label", "证件类型"),
                Win.AddDDL("vid-type x+5 w150 0x3 Choose" . (OcrResultParser.idTypes.findIndex(t => t == readGuest["idType"])), OcrResultParser.idTypes).onChange(handleProfileUpdate),
                Win.AddText("@use:pd-label vid-num-label", "证件号码"),
                Win.AddEdit("vid-num @use:pd-edit", readGuest["idNum"]).onChange(handleProfileUpdate),
                ; birthday
                Win.AddText("@use:pd-label vbirthday-label", "生日"),
                Win.AddDateTime("vbirthday x+5 w150 h25  Choose" . readGuest["birthday"].replace("-", "")).onChange(handleProfileUpdate),
                ; addr/region/country
                Win.AddText("@use:pd-label " (readGuest["guestType"] == "国外旅客" ? "vaddr-label" : "vcountry-label"), "地址/地区"),
                readGuest["guestType"] == "国外旅客" 
                    ? Win.AddComboBox(
                        "vcountry x+5 yp+3 w150 Choose" . PMN_FillIn.dict.iso3661List.map(item => item["nameCN"]).findIndex(item => item == readGuest["addr"]), 
                        countryList
                     ).onChange(handleCountrySelect, 500)
                    : Win.AddEdit("vaddr @use:pd-edit", readGuest["addr"]).onChange(handleProfileUpdate),
                ; tel
                Win.AddText("@use:pd-label", "联系电话"),
                Win.AddEdit("vtel @use:pd-edit", readGuest["tel"]).onChange(handleProfileUpdate),
                ; guardian informations
                readGuest.has("guardianInfo") && readGuest["guardianInfo"].Capacity > 0 && [
                    Win.AddText("xs10 yp+40 w225 0x10 0x200", "divider"),
                    Win.AddText("@use:pd-label yp+10", "监护人姓名"),
                    Win.AddEdit("vguardian-name @use:pd-edit", readGuest["guardianInfo"]["guardianName"]).onChange(handleProfileUpdate),
                    Win.AddText("@use:pd-label", "监护人电话"),
                    Win.AddEdit("vguardian-tel @use:pd-edit", readGuest["guardianInfo"]["guardianTel"]).onChange(handleProfileUpdate),
                    Win.AddText("@use:pd-label", "监护人关系"),
                    Win.AddEdit("vguardian-relation @use:pd-edit", readGuest["guardianInfo"]["guardianRelation"]).onChange(handleProfileUpdate),
                ],
                ; registered time
                Win.AddText("xs10 yp+40 w225 0x10 0x200", "divider"),
                Win.AddText("@use:pd-label yp+10", "登记时间"),
                Win.AddDateTime("vreg-time x+5 w150 h25 Disabled Choose" . readGuest["regTime"], "yyyy/MM/dd HH:mm").onChange(handleProfileUpdate),
                ; btns
                Win.AddButton("vclose-btn x20 h30 w115", "关 闭 (&C)").onClick((*) => handleClose(false)),
                Win.AddButton("x+15 h30 w115 Default", "保 存 (&S)").onClick(handleSave)
            ]
        )
        if (ocrReadGuest) {
            StackBox(
                Win, 
                {
                    font: {
                        name: "微软雅黑",
                        options: "s10 bold"
                    },
                    groupbox: {
                        title: "OCR 详情",
                        options: 
                            "Section vocr-read-detail-sb " .
                            "@relative[x+10]:read-detail-sb " .
                            "@align[y]:read-detail-sb " .
                            "w245 h" . String(defineStackboxHeight()) " "
                    }
                },
                () => [
                    ; room no.
                    Win.AddText("@use:pd-label yp+24", "房号"),
                    Win.AddEdit("@use:pd-edit ReadOnly", ocrReadGuest["roomNum"]),
                    ; name
                    Win.AddText("@use:pd-label", "全名"),
                    Win.AddEdit("@use:pd-edit ReadOnly", ocrReadGuest["name"]),
                    ocrReadGuest["guestType"] != "内地旅客" && [
                        Win.AddText("@use:pd-label", "英文姓"),
                        Win.AddEdit("@use:pd-edit ReadOnly", ocrReadGuest["nameLast"]),
                        Win.AddText("@use:pd-label", "英文名"),
                        Win.AddEdit("@use:pd-edit ReadOnly", ocrReadGuest["nameFirst"]),
                    ],
                    ; gender
                    Win.AddText("@use:pd-label", "性别"),
                    Win.AddDDL("Disabled x+5 w150  Choose" . (ocrReadGuest["gender"] == "男" ? 1 : 2), ["男", "女"]),
                    ; id type/num
                    Win.AddText("@use:pd-label", "证件信息"),
                    Win.AddDDL("Disabled x+5 w150 0x3 Choose" . (OcrResultParser.idTypes.findIndex(t => t == ocrReadGuest["idType"])), OcrResultParser.idTypes),
                    Win.AddText("@use:pd-label ", "证件号码"),
                    Win.AddEdit("ReadOnly @use:pd-edit", ocrReadGuest["idNum"]),
                    ; birthday
                    Win.AddText("@use:pd-label", "生日"),
                    Win.AddDateTime("Disabled x+5 w150 h25  Choose" . ocrReadGuest["birthday"].replace("-", "")),
                    ; addr/region/country
                    Win.AddText("@use:pd-label", "地址/地区"),
                    readGuest["guestType"] == "国外旅客" 
                        ? Win.AddComboBox(
                            "x+5 yp+3 w150 Choose" . PMN_FillIn.dict.iso3661List.map(item => item["nameCN"]).findIndex(item => item == readGuest["addr"]), 
                            countryList
                         )
                        : Win.AddEdit("@use:pd-edit", readGuest["addr"]),
                    ; conflict state
                    Win.AddText("vconflict-state @align[y]:close-btn @align[xw]:ocr-read-detail-sb h30 0x200 Center", "").SetFont("s13 bold")
                ]
            )
        }
        StackBox(
            Win,
            {
                font: {
                    name: "微软雅黑",
                    options: "s10 bold"
                },
                groupbox: {
                    title:  "识别原文",
                    options: (
                        "vocr-raw-text-gb Section Hidden w245 "
                        "@align[y]:read-detail-sb " 
                        "@relative[x+10]:" (ocrReadGuest ? "ocr-read-detail-sb" : "read-detail-sb") " "
                        "h" . String(defineStackboxHeight()) " "
                    )
                }
            },
            () => [
                Win.AddEdit(
                    "Hidden ReadOnly -Wrap vocr-raw-text xs15 yp+25 w215 h" String(defineStackboxHeight() - 45), 
                    ocrReadGuest ? ocrReadGuest.rawText : readGuest.HasOwnProp("rawText") ? readGuest.rawText : ""
                )
            ]
        )
        StackBox(
            Win, 
            {
                name: "id-pic-sb",
                font: {
                    name: "微软雅黑",
                    options: "s10 bold"
                },
                groupbox: {
                    title: " ".repeat(8) . "证件图片",
                    options: (
                        "vid-pic-gb Section "
                        "@align[y]:read-detail-sb " 
                        "@relative[x+10]:" (ocrReadGuest ? "ocr-read-detail-sb" : "read-detail-sb") " "
                        "h" . String(defineStackboxHeight()) " "
                    )
                }
            },
            () => [
                Win.AddButton("xs5 yp w25 h20", ">>").SetFont("bold").onClick(handleShowOcrRawText),
                Win.AddPic(
                    "vid-pic xs20 yp+30 w-1 " . 
                    "h" . (defineStackboxHeight() - 50), origPic
                    ).onDoubleClick((*) => Run(origPic), Win.Opt("-AlwaysOnTop")),
                Win.AddButton("vrt-left @align[y]:close-btn @align[x]:id-pic-gb h30 w30", "↺").SetFont("s13").onClick(handlePicRotate),
                Win.AddButton("vrt-right @align[y]:close-btn x+5 h30 w30", "↻").SetFont("s13").onClick(handlePicRotate),
                Win.AddButton("@align[y]:close-btn x+5 h30 w110 " (!origPic ? "Disabled" : ""), "重新识别").onClick(handleRedoOcr),
            ]
        )
    }

    return (
        render(),
        onMount()
    )

}