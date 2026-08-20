/**
 * @file icu_c_shim.h
 * @brief Minimal declarations for ICU's C collation API on tvOS.
 *
 * Apple ships libicucore on tvOS but publishes only a subset of ICU's headers:
 * unicode/ucol.h and the whole C++ API (coll.h, unistr.h, stringpiece.h) are
 * absent, and libicucore exports no ICU C++ symbols at all -- vendoring the
 * headers would still fail to link. It does export the 70 ucol_* C entry
 * points, unsuffixed (Apple builds ICU with U_DISABLE_RENAMING=1).
 *
 * So on tvOS we declare the handful of C entry points we need and drive
 * collation through them. The enum values below are part of ICU's stable ABI.
 */
#pragma once

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

#if defined(__APPLE__) && TARGET_OS_TV

#include <unicode/utypes.h>

struct UCollator;
typedef struct UCollator UCollator;

typedef enum
{
    MEGA_UCOL_NUMERIC_COLLATION = 7, // UColAttribute
} MegaUColAttribute;

typedef enum
{
    MEGA_UCOL_ON = 17, // UColAttributeValue
} MegaUColAttributeValue;

typedef enum
{
    MEGA_UCOL_TERTIARY = 2, // UCollationStrength
} MegaUCollationStrength;

extern "C"
{
    UCollator* ucol_open(const char* loc, UErrorCode* status);
    void ucol_close(UCollator* coll);
    void ucol_setStrength(UCollator* coll, int strength);
    void ucol_setAttribute(UCollator* coll, int attr, int value, UErrorCode* status);
    int ucol_strcollUTF8(const UCollator* coll,
                         const char* source,
                         int32_t sourceLength,
                         const char* target,
                         int32_t targetLength,
                         UErrorCode* status);
}

#endif // __APPLE__ && TARGET_OS_TV
