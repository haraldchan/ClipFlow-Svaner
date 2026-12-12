class PassportMRZ {

    ; ============================================================
    ; PUBLIC API
    ; ============================================================

    /**
     * Parse TD1, TD2 or TD3 MRZ.
     * 
     * @param input Raw OCR text
     * @param maxAge Maximum accepted age for DOB
     * @returns Map of parsed document information
     */
    static Parse(input, maxAge := 120) {
        data := this.Normalize(input)

        format := data["Format"]
        lines := data["Lines"]

        line1 := lines[1]
        line2 := lines.Length >= 2 ? lines[2] : ""
        line3 := lines.Length = 3 ? lines[3] : ""

        info := Map(
            "Format", format,
            "DocumentCode", "",
            "IssuingCountry", "",
            "Surname", "",
            "GivenNames", "",
            "DocumentNumber", "",
            "DocumentNumberCheckDigit", "",
            "Nationality", "",
            "DateOfBirth", "",
            "DateOfBirthRaw", "",
            "DateOfBirthCheckDigit", "",
            "Sex", "",
            "ExpiryDate", "",
            "ExpiryDateRaw", "",
            "ExpiryDateCheckDigit", "",
            "OptionalData", "",
            "OptionalDataCheckDigit", "",
            "CompositeCheckDigit", "",
            "MRZLine1", line1,
            "MRZLine2", line2,
            "MRZLine3", line3
        )

        ; --------------------------------------------------------
        ; TD1: 3 x 30
        ; --------------------------------------------------------

        if (format = "TD1") {
            nameField := line3

            info["DocumentCode"] := SubStr(line1, 1, 2)
            info["IssuingCountry"] := SubStr(line1, 3, 3)

            info["DocumentNumber"] := RTrim(SubStr(line1, 6, 9), "<")
            info["DocumentNumberCheckDigit"] := SubStr(line1, 15, 1)

            info["DateOfBirthRaw"] := SubStr(line2, 1, 6)
            info["DateOfBirthCheckDigit"] := SubStr(line2, 7, 1)

            info["Sex"] := SubStr(line2, 8, 1)

            info["ExpiryDateRaw"] := SubStr(line2, 9, 6)
            info["ExpiryDateCheckDigit"] := SubStr(line2, 15, 1)

            info["Nationality"] := SubStr(line2, 16, 3)

            info["OptionalData"] :=
            SubStr(line1, 16, 15)
                . SubStr(line2, 19, 11)

            info["CompositeCheckDigit"] := SubStr(line2, 30, 1)
        }

        ; --------------------------------------------------------
        ; TD2: 2 x 36
        ; --------------------------------------------------------
        else if (format = "TD2") {
            nameField := SubStr(line1, 6, 31)

            info["DocumentCode"] := SubStr(line1, 1, 2)
            info["IssuingCountry"] := SubStr(line1, 3, 3)

            info["DocumentNumber"] := RTrim(SubStr(line2, 1, 9), "<")
            info["DocumentNumberCheckDigit"] := SubStr(line2, 10, 1)

            info["Nationality"] := SubStr(line2, 11, 3)

            info["DateOfBirthRaw"] := SubStr(line2, 14, 6)
            info["DateOfBirthCheckDigit"] := SubStr(line2, 20, 1)

            info["Sex"] := SubStr(line2, 21, 1)

            info["ExpiryDateRaw"] := SubStr(line2, 22, 6)
            info["ExpiryDateCheckDigit"] := SubStr(line2, 28, 1)

            info["OptionalData"] := SubStr(line2, 29, 7)

            info["CompositeCheckDigit"] := SubStr(line2, 36, 1)
        }

        ; --------------------------------------------------------
        ; TD3: 2 x 44
        ; --------------------------------------------------------

        else if (format = "TD3") {
            nameField := SubStr(line1, 6, 39)

            info["DocumentCode"] := SubStr(line1, 1, 2)
            info["IssuingCountry"] := SubStr(line1, 3, 3)

            info["DocumentNumber"] := RTrim(SubStr(line2, 1, 9), "<")
            info["DocumentNumberCheckDigit"] := SubStr(line2, 10, 1)

            info["Nationality"] := SubStr(line2, 11, 3)

            info["DateOfBirthRaw"] := SubStr(line2, 14, 6)
            info["DateOfBirthCheckDigit"] := SubStr(line2, 20, 1)

            info["Sex"] := SubStr(line2, 21, 1)

            info["ExpiryDateRaw"] := SubStr(line2, 22, 6)
            info["ExpiryDateCheckDigit"] := SubStr(line2, 28, 1)

            info["OptionalData"] := SubStr(line2, 29, 14)
            info["OptionalDataCheckDigit"] := SubStr(line2, 43, 1)

            info["CompositeCheckDigit"] := SubStr(line2, 44, 1)
        }

        ; --------------------------------------------------------
        ; Parse names
        ; --------------------------------------------------------

        names := this.ParseName(nameField)

        info["Surname"] := names["Surname"]
        info["GivenNames"] := names["GivenNames"]

        ; --------------------------------------------------------
        ; Convert dates
        ; --------------------------------------------------------

        info["DateOfBirth"] :=
        this.ParseDate(info["DateOfBirthRaw"], "DOB", maxAge)

        info["ExpiryDate"] :=
        this.ParseDate(info["ExpiryDateRaw"], "EXPIRY")

        return info
    }


    /**
     * Validate all applicable MRZ check digits.
     * 
     * Returns individual results and overall validity.
     */
    static Validate(input) {
        data := this.Normalize(input)

        format := data["Format"]
        lines := data["Lines"]

        line1 := lines[1]
        line2 := lines.Length >= 2 ? lines[2] : ""

        results := Map()
        allValid := true

        ; --------------------------------------------------------
        ; TD1
        ; --------------------------------------------------------

        if (format = "TD1") {
            results["DocumentNumber"] :=
            this.Check(SubStr(line1, 6, 9), SubStr(line1, 15, 1))

            results["DateOfBirth"] :=
            this.Check(SubStr(line2, 1, 6), SubStr(line2, 7, 1))

            results["ExpiryDate"] :=
            this.Check(SubStr(line2, 9, 6), SubStr(line2, 15, 1))

            compositeInput :=
                SubStr(line1, 6, 25)
                . SubStr(line2, 1, 7)
                . SubStr(line2, 9, 7)
                . SubStr(line2, 19, 11)

            results["Composite"] :=
            this.Check(compositeInput, SubStr(line2, 30, 1))
        }

        ; --------------------------------------------------------
        ; TD2
        ; --------------------------------------------------------
        else if (format = "TD2") {
            results["DocumentNumber"] :=
            this.Check(SubStr(line2, 1, 9), SubStr(line2, 10, 1))

            results["DateOfBirth"] :=
            this.Check(SubStr(line2, 14, 6), SubStr(line2, 20, 1))

            results["ExpiryDate"] :=
            this.Check(SubStr(line2, 22, 6), SubStr(line2, 28, 1))

            compositeInput :=
                SubStr(line2, 1, 10)
                . SubStr(line2, 14, 7)
                . SubStr(line2, 22, 14)

            results["Composite"] :=
            this.Check(compositeInput, SubStr(line2, 36, 1))
        }

        ; --------------------------------------------------------
        ; TD3
        ; --------------------------------------------------------

        else if (format = "TD3") {
            results["DocumentNumber"] :=
            this.Check(SubStr(line2, 1, 9), SubStr(line2, 10, 1))

            results["DateOfBirth"] :=
            this.Check(SubStr(line2, 14, 6), SubStr(line2, 20, 1))

            results["ExpiryDate"] :=
            this.Check(SubStr(line2, 22, 6), SubStr(line2, 28, 1))

            results["OptionalData"] :=
            this.Check(SubStr(line2, 29, 14), SubStr(line2, 43, 1))

            compositeInput :=
                SubStr(line2, 1, 10)
                . SubStr(line2, 14, 7)
                . SubStr(line2, 22, 22)

            results["Composite"] :=
            this.Check(compositeInput, SubStr(line2, 44, 1))
        }

        for name, valid in results {
            if (!valid)
                allValid := false
        }

        results["Format"] := format
        results["Valid"] := allValid

        return results
    }


    /**
     * Normalize passport MRZ.
     * 
     * Supports TD2 and TD3.
     * 
     * Recovery:
     * - Internal spaces/tabs become "<"
     * - Missing trailing padding on line 1 is restored.
     * - Missing optional-data padding on line 2 is restored
     *   before the final check digit(s).
     * 
     * @param input Raw OCR output
     * @param format Default format for incomplete MRZ ("TD3")
     */
    static Normalize(input, format := "TD3") {
        ; Preserve line boundaries.
        input := StrReplace(input, "`r")

        rawLines := StrSplit(input, "`n")
        lines := []

        for rawLine in rawLines {
            ; Remove leading/trailing layout whitespace.
            rawLine := Trim(rawLine, " `t")

            if (rawLine = "")
                continue

            ; Internal whitespace represents a lost placeholder.
            line := RegExReplace(rawLine, "[ \t]+", "<")

            line := StrUpper(line)
            lines.Push(line)
        }

        if (lines.Length != 2)
            throw ValueError("Passport MRZ must contain exactly 2 lines.")

        line1 := lines[1]
        line2 := lines[2]

        ; --------------------------------------------------------
        ; Determine format
        ; --------------------------------------------------------

        if (StrLen(line2) = 36)
            format := "TD2"
        else if (StrLen(line2) = 44)
            format := "TD3"
        else
            format := StrUpper(format)

        if (format != "TD2" && format != "TD3")
            throw ValueError("Unsupported passport format: " format)

        expectedLength := format = "TD2" ? 36 : 44

        ; Number of trailing check digits on line 2.
        suffixLength := format = "TD2" ? 1 : 2

        ; --------------------------------------------------------
        ; Validate line 1
        ; --------------------------------------------------------

        if (StrLen(line1) > expectedLength)
            throw ValueError("Line 1 exceeds expected length.")

        if (StrLen(line1) < 5)
            throw ValueError("Line 1 is too short.")

        ; Restore trailing name-field padding.
        missing := expectedLength - StrLen(line1)

        Loop missing
            line1 .= "<"

        ; --------------------------------------------------------
        ; Validate line 2
        ; --------------------------------------------------------

        if (StrLen(line2) > expectedLength)
            throw ValueError("Line 2 exceeds expected length.")

        ; First 28 characters contain fixed-position fields.
        ; Remaining characters contain optional data and checksums.
        if (StrLen(line2) < 28 + suffixLength)
            throw ValueError("Line 2 is too short for recovery.")

        ; Preserve the final check digit(s).
        suffix := SubStr(
            line2,
            StrLen(line2) - suffixLength + 1,
            suffixLength
        )

        ; Check digits must be numeric.
        if !RegExMatch(suffix, "^\d{" suffixLength "}$")
            throw ValueError("Missing or invalid final check digit(s).")

        ; Extract optional data.
        optionalData := SubStr(
            line2,
            29,
            StrLen(line2) - 28 - suffixLength
        )

        ; Restore missing filler characters in optional data.
        missing := expectedLength - StrLen(line2)

        filler := ""

        Loop missing
            filler .= "<"

        ; Reconstruct line 2 without shifting check digits.
        line2 :=
            SubStr(line2, 1, 28)
            . optionalData
            . filler
            . suffix

        ; --------------------------------------------------------
        ; Validate characters
        ; --------------------------------------------------------

        if !RegExMatch(line1, "^[A-Z0-9<]+$")
            throw ValueError("Invalid characters in line 1.")

        if !RegExMatch(line2, "^[A-Z0-9<]+$")
            throw ValueError("Invalid characters in line 2.")

        if (SubStr(line1, 1, 1) != "P")
            throw ValueError("Not a passport MRZ.")

        ; --------------------------------------------------------
        ; Return normalized data
        ; --------------------------------------------------------

        return Map(
            "Format", format,
            "Lines", [line1, line2]
        )
    }


    static ParseName(nameField) {
        ; Find one or more consecutive filler characters.
        ; The first filler sequence separates surname and given names.
        separator := RegExMatch(nameField, "<+")

        if (separator) {
            surname := SubStr(nameField, 1, separator - 1)
            givenNames := SubStr(nameField, separator)
        } else {
            surname := nameField
            givenNames := ""
        }

        ; Remove remaining filler characters and normalize spaces.
        surname := Trim(RegExReplace(surname, "<+", " "))
        givenNames := Trim(RegExReplace(givenNames, "<+", " "))

        surname := Trim(RegExReplace(surname, "\s+", " "))
        givenNames := Trim(RegExReplace(givenNames, "\s+", " "))

        return Map(
            "Surname", surname,
            "GivenNames", givenNames,
            "NameSeparatorFound", separator != 0
        )
    }


    ; ============================================================
    ; CHECK DIGIT ENGINE
    ; ============================================================

    /**
     * Convert MRZ character to numeric value.
     */
    static CharacterValue(char) {
        code := Ord(char)

        ; 0-9
        if (code >= 48 && code <= 57)
            return code - 48

        ; A-Z
        if (code >= 65 && code <= 90)
            return code - 55

        ; <
        if (code = 60)
            return 0

        throw ValueError("Invalid MRZ character: " char)
    }


    /**
     * Calculate ICAO 7-3-1 check digit.
     */
    static CalculateCheckDigit(input) {
        weights := [7, 3, 1]
        sum := 0

        Loop Parse input {
            value := this.CharacterValue(A_LoopField)

            weight := weights[Mod(A_Index - 1, 3) + 1]

            sum += value * weight
        }

        return Mod(sum, 10)
    }


    /**
     * Compare calculated check digit against expected value.
     */
    static Check(input, expected) {
        if (StrLen(expected) != 1)
            return false

        code := Ord(expected)

        if (code < 48 || code > 57)
            return false

        return this.CalculateCheckDigit(input) = code - 48
    }


    ; ============================================================
    ; DATE ENGINE
    ; ============================================================

    /**
     * Convert YYMMDD into YYYY-MM-DD.
     * 
     * DOB:
     *   Current century, unless resulting date is in the future.
     *   Maximum age is configurable.
     * 
     * EXPIRY:
     *   Uses a 50-year century pivot.
     */
    static ParseDate(mrzDate, type := "DOB", maxAge := 120) {
        if !RegExMatch(mrzDate, "^\d{6}$")
            throw ValueError("Invalid MRZ date: " mrzDate)

        yy := Integer(SubStr(mrzDate, 1, 2))
        mm := Integer(SubStr(mrzDate, 3, 2))
        dd := Integer(SubStr(mrzDate, 5, 2))

        today := FormatTime(, "yyyyMMdd")
        currentYear := Integer(SubStr(today, 1, 4))

        century := currentYear - Mod(currentYear, 100)

        year := century + yy

        type := StrUpper(type)

        ; --------------------------------------------------------
        ; Date of birth
        ; --------------------------------------------------------

        if (type = "DOB") {
            candidate := Format("{:04}{:02}{:02}", year, mm, dd)

            ; Future DOB -> previous century
            if (Integer(candidate) > Integer(today))
                year -= 100
        }

        ; --------------------------------------------------------
        ; Expiry date
        ; --------------------------------------------------------
        else if (type = "EXPIRY") {
            difference := year - currentYear

            if (difference > 50)
                year -= 100
            else if (difference < -50)
                year += 100
        }
        else {
            throw ValueError("Unknown date type: " type)
        }

        ; Validate actual calendar date
        if !this.IsValidDate(year, mm, dd)
            throw ValueError(
                "Invalid calendar date: "
                Format("{:02}{:02}{:02}", yy, mm, dd)
            )

        ; --------------------------------------------------------
        ; Validate age
        ; --------------------------------------------------------

        if (type = "DOB") {
            age := currentYear - year

            birthday := Format("{:02}{:02}", mm, dd)
            currentBirthday := SubStr(today, 5, 4)

            if (currentBirthday < birthday)
                age -= 1

            if (age < 0 || age > maxAge)
                throw ValueError(
                    "DOB outside allowed age range: "
                    Format("{:04}-{:02}-{:02}", year, mm, dd)
                )
        }

        return Format("{:04}-{:02}-{:02}", year, mm, dd)
    }


    /**
     * Validate Gregorian calendar date.
     */
    static IsValidDate(year, month, day) {
        if (month < 1 || month > 12)
            return false

        if (day < 1)
            return false

        days := [
            31, 28, 31, 30, 31, 30,
            31, 31, 30, 31, 30, 31
        ]

        ; Leap year
        if (
            Mod(year, 400) = 0
            || (Mod(year, 4) = 0 && Mod(year, 100) != 0)
        ) {
            days[2] := 29
        }

        return day <= days[month]
    }
}