CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wno-c++11-narrowing -DWLR_USE_UNSTABLE
ifeq ($(CXX),g++)
    CXXFLAGS += --no-gnu-unique
endif
INCLUDES = $(shell pkg-config --cflags pixman-1 libdrm hyprland hyprgraphics libinput libudev wayland-server xkbcommon cairo)
SOURCES = main.cpp decoration.cpp bar.cpp gestures.cpp glass.cpp

desktop-hypr.so: $(SOURCES) $(wildcard *.hpp)
	$(CXX) $(CXXFLAGS) $(LDFLAGS) $(INCLUDES) $(SOURCES) -o $@

clean:
	rm -f desktop-hypr.so

.PHONY: clean
