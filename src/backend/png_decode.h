#ifndef FUNNY_BIRD_PNG_DECODE_H
#define FUNNY_BIRD_PNG_DECODE_H

#include <stddef.h>
#include <stdint.h>

int fb_decode_png(const void *data, size_t size, uint32_t *out_width,
                  uint32_t *out_height, uint8_t **out_pixels);

void fb_free_png_pixels(void *pixels);

#endif
