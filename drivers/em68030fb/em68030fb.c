/*
 * Copyright (c) 2026 hha0x617
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
 * OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
 * IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY DIRECT, INDIRECT,
 * INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT
 * NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
 * DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
 * THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
 * THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

/*
 * em68030fb - Em68030 virtual framebuffer driver for NetBSD
 *
 * Reads framebuffer parameters from the EMFB control registers at
 * $FFFE8000 and attaches as a genfb(4) device for wscons(4).
 *
 * Register map (offset from $FFFE8000):
 *   $00-$03  R    MAGIC      0x454D4642 ("EMFB")
 *   $04-$05  R    WIDTH      Horizontal resolution
 *   $06-$07  R    HEIGHT     Vertical resolution
 *   $08      R    BPP        Bits per pixel (8/16/32)
 *   $0A-$0B  R    STRIDE     Bytes per row
 *   $0C-$0F  R    VRAM_BASE  VRAM physical address
 *   $10-$13  R    VRAM_SIZE  VRAM size in bytes
 */

#include <sys/cdefs.h>
__KERNEL_RCSID(0, "$NetBSD$");

#include <sys/param.h>
#include <sys/device.h>
#include <sys/systm.h>

#include <machine/bus.h>
#include <machine/cpu.h>

#include <mvme68k/dev/mainbus.h>

#include <dev/wscons/wsconsio.h>
#include <dev/wscons/wsdisplayvar.h>
#include <dev/wsfb/genfbvar.h>

#define EMFB_BASE	0xFFFE8000
#define EMFB_SIZE	64
#define EMFB_MAGIC	0x454D4642	/* "EMFB" */

/* Register offsets */
#define EMFB_REG_MAGIC		0x00
#define EMFB_REG_WIDTH		0x04
#define EMFB_REG_HEIGHT		0x06
#define EMFB_REG_BPP		0x08
#define EMFB_REG_STRIDE		0x0A
#define EMFB_REG_VRAM_BASE	0x0C
#define EMFB_REG_VRAM_SIZE	0x10

struct em68030fb_softc {
	struct genfb_softc sc_gen;
	bus_space_tag_t sc_bust;
	bus_space_handle_t sc_bush;
	paddr_t sc_fb_paddr;
	vaddr_t sc_fb_vaddr;
	bus_size_t sc_fb_size;
};

static int em68030fb_match(device_t, cfdata_t, void *);
static void em68030fb_attach(device_t, device_t, void *);

static int em68030fb_ioctl(void *, void *, u_long, void *, int, struct lwp *);
static paddr_t em68030fb_mmap(void *, void *, off_t, int);

CFATTACH_DECL_NEW(em68030fb, sizeof(struct em68030fb_softc),
    em68030fb_match, em68030fb_attach, NULL, NULL);

static struct genfb_ops em68030fb_ops = {
	.genfb_ioctl = em68030fb_ioctl,
	.genfb_mmap = em68030fb_mmap,
};

static int
em68030fb_match(device_t parent, cfdata_t cf, void *aux)
{
	struct mainbus_attach_args *ma = aux;
	bus_space_tag_t bust = ma->ma_bust;
	bus_space_handle_t bush;
	uint32_t magic;

	if (strcmp(ma->ma_name, "em68030fb") != 0)
		return 0;

	if (bus_space_map(bust, EMFB_BASE, EMFB_SIZE, 0, &bush) != 0)
		return 0;

	magic = bus_space_read_4(bust, bush, EMFB_REG_MAGIC);
	bus_space_unmap(bust, bush, EMFB_SIZE);

	return magic == EMFB_MAGIC;
}

static void
em68030fb_attach(device_t parent, device_t self, void *aux)
{
	struct em68030fb_softc *sc = device_private(self);
	struct mainbus_attach_args *ma = aux;
	prop_dictionary_t dict = device_properties(self);
	uint16_t width, height, stride;
	uint8_t bpp;
	uint32_t vram_base, vram_size;

	sc->sc_gen.sc_dev = self;
	sc->sc_bust = ma->ma_bust;

	if (bus_space_map(sc->sc_bust, EMFB_BASE, EMFB_SIZE, 0,
	    &sc->sc_bush) != 0) {
		aprint_error(": failed to map registers\n");
		return;
	}

	/* Read framebuffer parameters from EMFB control registers */
	width = bus_space_read_2(sc->sc_bust, sc->sc_bush, EMFB_REG_WIDTH);
	height = bus_space_read_2(sc->sc_bust, sc->sc_bush, EMFB_REG_HEIGHT);
	bpp = bus_space_read_1(sc->sc_bust, sc->sc_bush, EMFB_REG_BPP);
	stride = bus_space_read_2(sc->sc_bust, sc->sc_bush, EMFB_REG_STRIDE);
	vram_base = bus_space_read_4(sc->sc_bust, sc->sc_bush,
	    EMFB_REG_VRAM_BASE);
	vram_size = bus_space_read_4(sc->sc_bust, sc->sc_bush,
	    EMFB_REG_VRAM_SIZE);

	aprint_normal(": Em68030 framebuffer %ux%u %ubpp stride=%u "
	    "@ 0x%08x (%u bytes)\n",
	    width, height, bpp, stride, vram_base, vram_size);

	sc->sc_fb_paddr = (paddr_t)vram_base;
	sc->sc_fb_size = (bus_size_t)vram_size;

	/*
	 * Map VRAM into kernel virtual address space.
	 * On m68k, addresses above 0xFF000000 are identity-mapped,
	 * but VRAM is in main RAM space, so we use bus_space_map.
	 */
	if (bus_space_map(sc->sc_bust, vram_base, vram_size,
	    BUS_SPACE_MAP_LINEAR, &sc->sc_bush) != 0) {
		aprint_error_dev(self, "failed to map VRAM\n");
		return;
	}
	sc->sc_fb_vaddr = (vaddr_t)bus_space_vaddr(sc->sc_bust, sc->sc_bush);

	/* Set genfb properties */
	prop_dictionary_set_uint32(dict, "width", width);
	prop_dictionary_set_uint32(dict, "height", height);
	prop_dictionary_set_uint8(dict, "depth", bpp);
	prop_dictionary_set_uint16(dict, "linebytes", stride);
	prop_dictionary_set_uint32(dict, "address", vram_base);
	prop_dictionary_set_uint64(dict, "virtual_address",
	    (uint64_t)sc->sc_fb_vaddr);

	prop_dictionary_set_bool(dict, "is_console", true);

	genfb_init(&sc->sc_gen);

	if (sc->sc_gen.sc_width == 0 || sc->sc_gen.sc_fbsize == 0) {
		aprint_normal_dev(self, ": disabled\n");
		return;
	}

	genfb_attach(&sc->sc_gen, &em68030fb_ops);
}

static int
em68030fb_ioctl(void *v, void *vs, u_long cmd, void *data, int flag,
    struct lwp *l)
{

	switch (cmd) {
	case WSDISPLAYIO_GTYPE:
		*(u_int *)data = WSDISPLAY_TYPE_GENFB;
		return 0;
	default:
		return EPASSTHROUGH;
	}
}

static paddr_t
em68030fb_mmap(void *v, void *vs, off_t off, int prot)
{
	struct em68030fb_softc *sc = v;

	if (off < 0 || (bus_size_t)off >= sc->sc_fb_size)
		return -1;

	return m68k_btop(sc->sc_fb_paddr + off);
}
