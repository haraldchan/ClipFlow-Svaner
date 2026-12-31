class OcrResultParser {
    static ocr := ""
    static idTypes := [
        "身份证",
        "国内护照",
        "港澳通行证",
        "港澳居民来往内地通行证",
        "台湾居民来往大陆通行证",
        "港澳台居民居住证",
        "普通护照",
        "外国人永久居留证",
    ]

    static ext := ""
    static getRawText(imageFile) {
        SplitPath(imageFile, , , &ext)
        this.ext := ext

        temp := GdiImage.Process(imageFile, A_Desktop "\temp." ext)
        loop {
            if (FileExist(temp)) {
                break
            }
        }

        file := FileOpen(temp, "r")
        data := Buffer(file.Length)
        file.RawRead(data)
        file.Close()

        result := this.ocr.ocr_from_binary(data, data.Size)
        ; msgbox result
        return result
    }

    static parse(imgFile) {
        if (!this.ocr) {
            this.ocr := RapidOcr({ models: A_ScriptDir "\lib\RapidOcr\models" })
        }
        loop 4 {
            rawText := this.getRawText(imgFile)
            parsed := this.tryParse(rawText)
            if (!parsed) {
                parsed := Error("无法识别")
                parsed.rawText := rawText
                parsed.guestType := "unknown"
                return parsed
            }

            parsed.rawText := rawText

            if (parsed && parsed is Map) {
                FileDelete(A_Desktop "\temp." this.ext)
                return parsed
            }
            else {
                GdiImage.Rotate(imgFile, 90)
            }

            if (A_Index == 4 && parsed is Error) {
                return parsed
            }
        }
    }

    static tryParse(rawText) {
        try {
            if (rawText.includes("公民身份号码")) {
                guestType := "内地旅客"
                return this.constructIdcLikeID(rawText)
            }
            
            if (rawText.includes("港澳通行证")) {
                guestType := "内地旅客"
                return this.constructHkMoTravelPermit(rawText)
            }
                        
            if (rawText.includes("港澳居民") || rawText.includes("台湾居民")) {
                guestType := "港澳台旅客"
                return this.constructHkMoTwID(rawText)
            }
            
            if (rawText.toLower().includes("<<<")) {
                guestType := "国外旅客"
                return this.constructPassport(rawText)
            }
            
            if (rawText.includes("国家移民管理局")) {
                guestType := "国外旅客"
                return this.constructChineseGreencard(rawText)
            }
        }
        catch Error as err {
            err.guestType := guestType
            return err
        }
    }

    static getAge(birthday) {
        fmtBirthday := birthday.replace("-")
        age := A_Year - fmtBirthday.toFormat("yyyy")

        hasHadBirthday := A_MM > fmtBirthday.toFormat("MM") ||
        (
            A_MM == fmtBirthday.toFormat("MM") &&
            A_MDay >= fmtBirthday.toFormat("dd")
        )

        return hasHadBirthday ? age - 1 : age
    }

    static correctAlpha(field) {
        corrections := Map(
            "0", "O",
            "1", "I",
            "5", "S",
            "8", "B"
        )

        for (num, letter in corrections) {
            if (field.includes(num)) {
                field := field.replace(num, letter)
            }
        }

        return field
    }

    static constructIdcLikeID(rawText) {
        windows := ["姓名", "性别", "出生", "民族", "住址", "公民身份号码"]
        jointText := rawText.replaceThese([" ", "`n", "`t"])

        isMainlander := !(rawText.split("`n").at(-1).replaceThese(["公民身份号码", "`t", " "]).startsWith("8"))

        guest := Map(
            "addr", "",
            "birthday", A_Now,
            "gender", "男",
            "guestType", isMainlander ? "内地旅客" : "港澳台旅客",
            "idNum", "",
            "idType", isMainlander ? "身份证" : "港澳台居民居住证",
            "name", "",
            "regTime", A_Now,
            "region", "中国",
            "roomNum", "",
            "tsId", utils.newGuid(),
            "tel", "",
            "guardianInfo", Map()
        )

        for (window in windows) {
            if (!isMainlander && window == "民族") {
                continue
            }
            jointText := jointText.replace(window, "<<")
        }
        parsedResult := jointText.split("<<").filter(item => item != "")

        guest["addr"] := parsedResult[isMainlander ? 5 : 4]
        guest["birthday"] := parsedResult[isMainlander ? 4 : 3].replaceThese(["年", "月"], "-")
            .replace("日")
            .split("-")
            .map(item => StrLen(item) < 2 ? "0" item : item)
            .join("-")
        if (this.getAge(guest["birthday"]) < 18) {
            guest["guardianInfo"] := Map(
                "guardianName", ""
                "guardianTel", ""
                "guardianRelation", ""
            )
        }

        guest["gender"] := parsedResult[2]
        guest["idNum"] := parsedResult[isMainlander ? 6 : 5]
        guest["name"] := parsedResult[1]
        if (!isMainlander) {
            guest["region"] := match(guest["idNum"], Map(
                n => n.startsWith("81"), "香港",
                n => n.startsWith("82"), "澳门",
                n => n.startsWith("83"), "台湾",
            ))

            res := PMN_FillIn.dict.getFullnamePinyin(guest["name"], guest["region"] == "台湾")
            guest["nameLast"] := res[1]
            guest["nameFirst"] := res[2]
        }

        return guest
    }

    static constructHkMoTravelPermit(rawText) {
        guest := Map(
            "addr", "",
            "birthday", A_Now,
            "gender", "男",
            "guestType", "内地旅客",
            "idNum", "",
            "idType", "港澳通行证",
            "name", "",
            "regTime", A_Now,
            "region", "中国",
            "roomNum", "",
            "tsId", utils.newGuid(),
            "tel", "",
            "guardianInfo", Map()
        )

        lines := rawText.split("`n")

        guest["name"] := lines[3]

        genderAndBirthday := lines[6].replaceThese(["`t", " "], " ").split(" ")
        guest["gender"] := genderAndBirthday.at(-1)
        guest["birthday"] := genderAndBirthday.at(-2).replaceThese([",", "."], "-")
        if (this.getAge(guest["birthday"]) < 18) {
            guest["guardianInfo"] := Map(
                "guardianName", "",
                "guardianTel", "",
                "guardianRelation", ""
            )
        }


        mrzLine := lines.at(-1).split("<")
        guest["idNum"] := mrzLine[1].substr(3, 11)

        provinceLine := lines.at(-2).replaceThese([" ", "`t"], ",").split(",")
        guest["addr"] := provinceLine.Length == 2 ? provinceLine[2] : ""

        isValid := DateDiff(A_Now, "20" mrzLine[2].substr(1, 6), "Days") <= 0
        if (!isValid) {
            MsgBox("证件已过期", POPUP_TITLE, "4096 icon!")
        }

        return guest
    }

    static constructHkMoTwID(rawText) {
        guest := Map(
            "addr", "",
            "birthday", A_Now,
            "gender", "男",
            "guestType", "港澳台旅客",
            "idNum", "",
            "idType", rawText.includes("港澳") ? "港澳居民来往内地通行证" : "台湾居民来往大陆通行证",
            "name", "",
            "nameLast", "",
            "nameFirst", "",
            "regTime", A_Now,
            "region", "",
            "roomNum", "",
            "tsId", utils.newGuid(),
            "tel", "",
            "guardianInfo", Map()
        )

        lines := rawText.split("`n")

        isValid := DateDiff(A_Now, lines[7].split("-")[2].replace("."), "Days") <= 0
        if (!isValid) {
            MsgBox("证件已过期", POPUP_TITLE, "4096 icon!")
        }

        guest["name"] := lines[2]
        fullnameRoman := this.correctAlpha(lines[3].replaceThese([",", "."], ",")).split(",")
        guest["nameLast"] := fullnameRoman[1].trim()
        guest["nameFirst"] := fullnameRoman[2].trim()


        dobAndGender := lines[5].split("`t").map(item => item.trim())
        guest["birthday"] := dobAndGender.at(-2).replace(".", "-")
        guest["gender"] := dobAndGender.at(-1)

        guest["idNum"] := lines[11].replace("`t")
        guest["region"] := guest["addr"] := match(guest["idNum"], Map(
            id => id.startsWith("H"), "香港",
            id => id.startsWith("M"), "澳门",
        ), "台湾")
        guest["addr"] := guest["region"]

        return guest
    }

    static constructPassport(rawText) {
        lines := rawText.split("`n")

        mrzLines := lines.at(-2) . "`n" . lines.at(-1)
        validateRes := PassportMRZ.Validate(mrzLines)
        mrzRes := PassportMRZ.parse(mrzLines)

        isChinese := mrzRes["IssuingCountry"] == "CHN"
        isMrzOnly := lines.Length == 2 && validateRes["Format"] == "TD3"

        guest := Map(
            "addr", "",
            "birthday", A_Now,
            "gender", "男",
            "guestType", isChinese ? "内地旅客" : "国外旅客",
            "idNum", "",
            "idType", isChinese ? "国内护照" : "普通护照",
            "name", "",
            "nameLast", "",
            "nameFirst", "",
            "regTime", A_Now,
            "region", "",
            "country", "",
            "roomNum", "",
            "tsId", utils.newGuid(),
            "tel", "",
            "guardianInfo", Map()
        )


        if !(DateDiff(A_Now, mrzRes["ExpiryDate"].replace("-"), "Days") <= 0) {
            MsgBox("证件已过期", POPUP_TITLE, "4096 icon!")
        }

        guest["addr"] := PMN_FillIn.dict.iso3661List.find(item => item["alpha3"] == mrzRes["Nationality"])["nameCN"]
        if (isChinese && !isMrzOnly) {
            guest["addr"] := lines[lines.findIndex(l => (l.includes("issue") || l.includes("签发"))) + 1].split("/")[1]
        }
        ; else {
        ;     guest["addr"] := ""
        ; }

        guest["birthday"] := mrzRes["DateOfBirth"]
        guest["gender"] := mrzRes["Sex"] == "M" ? "男" : "女"
        guest["idNum"] := mrzRes["DocumentNumber"]
        guest["nameFirst"] := this.correctAlpha(mrzRes["GivenNames"])
        guest["nameLast"] := this.correctAlpha(mrzRes["Surname"])
        guest["name"] := guest["nameLast"] ", " guest["nameFirst"]
        if (isChinese && !isMrzOnly) {
            guest["name"] := lines[lines.findIndex(l => (l.includes("Name") || l.includes("姓名"))) + 1].split("/")[1]
        }

        guest["region"] := isChinese ? "中国" : ""
        guest["country"] := isChinese ? "" : guest["addr"]

        return guest
    }

    static constructChineseGreencard(rawText) {
        lines := rawText.split("`n")
        guest := Map(
            "addr", "",
            "birthday", A_Now,
            "gender", "男",
            "guestType", "国外旅客",
            "idNum", "",
            "idType", "外国人永久居留证",
            "name", "",
            "nameLast", "",
            "nameFirst", "",
            "regTime", A_Now,
            "region", "",
            "country", "",
            "roomNum", "",
            "tsId", utils.newGuid(),
            "tel", "",
            "guardianInfo", Map()
        )

        fullname := this.correctAlpha(lines[1].replaceThese([",", ".", " "], " ")).split(" ")
        guest["nameLast"] := fullname[1]
        guest["nameFirst"] := fullname[2]
        guest["name"] := fullname.join(", ")

        guest["gender"] := lines[4].substr(1, 1)
        guest["birthday"] := lines[4].substr(-10).replace(".", "-")

        guest["country"] := lines[6].split("/")[1]
        guest["addr"] := guest["country"] 

        if !(DateDiff(A_Now, lines[8].substr(-10).replace("."), "Days") <= 0) {
            MsgBox("证件已过期", POPUP_TITLE, "4096 icon!")
        }

        guest["idNum"] := lines.at(-1)

        return guest
    }
}