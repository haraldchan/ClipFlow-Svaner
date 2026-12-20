class OcrResultParser {
    static ocr := ""

    static getRawText(imageFile) {
        SplitPath(imageFile, , , &ext)
        temp := GdiImage.Process(imageFile, A_Desktop "\temp." ext)
        loop {
            if (FileExist(temp.path)) {
                break
            }
        }

        file := FileOpen(temp.path, "r")
        data := Buffer(file.Length)
        file.RawRead(data)
        file.Close()
        FileDelete(temp.path)

        result := this.ocr.ocr_from_binary(data, data.Size)
        return result
    }

    static parse(imgFile) {
        if (!this.ocr) {
            this.ocr := RapidOcr({ models: A_ScriptDir '\lib\RapidOcr\models' })
        }

        loop 4 {
            parsed := this.tryParse(imgFile)
            if (parsed && parsed is Map) {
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

    static tryParse(imgFile) {
        rawText := this.getRawText(imgFile)

        try {
            if (rawText.includes("公民身份号码")) {
                guestType := "内地旅客"
                return this.constructIdcLikeID(rawText)
            }

            if (rawText.includes("港澳") || rawText.includes("台湾")) {
                guestType := "港澳台旅客"
                return this.constructHkMoTwID(rawText)
            }

            if (rawText.toLower().includes("ssport")) {
                guestType := "国外旅客"
                return this.constructPassport(rawText)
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

    static constructIdcLikeID(rawText) {
        windows := ["姓名", "性别", "出生", "民族", "住址", "公民身份号码"]
        jointText := rawText.replaceThese([" ", "`n", "`t"])

        isMainlander := jointText.includes("民族")

        guest := Map(
            "addr", "",
            "birthday", "",
            "gender", "",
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

    static constructHkMoTwID(rawText) {
        guest := Map(
            "addr", "",
            "birthday", "",
            "gender", "",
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

        lineIndexes := [2, 5, 7, 11]
        lines := rawText.split("`n")

        isValid := DateDiff(A_Now, lines[7].split("-")[2].replace("."), "Days") <= 0
        if (!isValid) {
            MsgBox("证件已过期", POPUP_TITLE, "4096 icon!")
            return
        }

        guest["name"] := lines[2]
        if (rawText.includes("港澳")) {
            res := PMN_FillIn.dict.getFullnamePinyinCantonese(guest["name"])
            guest["nameLast"] := res[1]
            guest["nameFirst"] := res[2]
        }
        else {
            res := PMN_FillIn.dict.getFullnamePinyin(guest["name"], true)
            guest["nameLast"] := res[1]
            guest["nameFirst"] := res[2]
        }

        dobAndGender := lines[5].split("`t").map(item => item.trim())
        guest["birthday"] := dobAndGender[1].replace(".", "-")
        guest["gender"] := dobAndGender[2]

        guest["idNum"] := lines[11].replace("`t")
        guest["region"] := guest["addr"] := match(guest["idNum"], Map(
            id => id.startsWith("H"), "香港",
            id => id.startsWith("M"), "澳门",
        ), "台湾")

        return guest
    }

    static constructPassport(rawText) {
        lines := rawText.split("`n")
        isChinese := rawText.includes("中华人民共和国")

        guest := Map(
            "addr", "",
            "birthday", "",
            "gender", "",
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

        mrzLines := lines.at(-2) . "`n" . lines.at(-1)
        validateRes := PassportMRZ.Validate(mrzLines)

        mrzRes := PassportMRZ.parse(mrzLines)
        if !(DateDiff(A_Now, mrzRes["ExpiryDate"].replace("-"), "Days") <= 0) {
            MsgBox("证件已过期", POPUP_TITLE, "4096 icon!")
            return
        }

        guest["addr"] := PMN_FillIn.dict.iso3661List.find(item => item["alpha3"] == mrzRes["Nationality"])["nameCN"]
        guest["birthday"] := mrzRes["DateOfBirth"]
        guest["gender"] := mrzRes["Sex"] == "M" ? "男" : "女"
        guest["idNum"] := mrzRes["DocumentNumber"]
        guest["nameFirst"] := mrzRes["GivenNames"]
        guest["nameLast"] := mrzRes["Surname"]
        guest["name"] := isChinese ? lines[8] : mrzRes["Surname"] ", " mrzRes["GivenNames"]
        guest["region"] := isChinese ? "中国" : ""
        guest["country"] := isChinese ? "" : guest["addr"]

        return guest
    }
}