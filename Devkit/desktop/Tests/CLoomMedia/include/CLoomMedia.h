#ifndef CLOOM_MEDIA_H
#define CLOOM_MEDIA_H

#include "../../../../media/include/loom_media.h"

static inline LoomMedia loom_media_open(const uint8_t *_Nonnull data, size_t length) {
    return loom_media_open_bytes((LoomMediaBytes){data, length});
}

static inline bool loom_media_first_frame(LoomMedia media, uint8_t *_Nonnull rgba, size_t length) {
    return loom_media_frame_at(media, 0, (LoomMediaBuffer){rgba, length});
}

#endif
