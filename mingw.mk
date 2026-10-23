# Cross-compilation toolchain
CC = x86_64-w64-mingw32-gcc
AR = x86_64-w64-mingw32-ar
RANLIB = x86_64-w64-mingw32-ranlib
COMPAT_MINGW_DIR = 3rd/compat-mingw

LUA_CLIB_PATH ?= luaclib
CSERVICE_PATH ?= cservice
RS232_CLIB_PATH ?= luaclib/rs232

SKYNET_BUILD_PATH ?= .

# Skynet linking and include options
SKYNET_LINK_LIBS = -L$(SKYNET_BUILD_PATH) -lskynet
SKYNET_INCLUDES = -Iskynet-src -I$(COMPAT_MINGW_DIR) -I$(LUA_INC)
SKYNET_DLL ?= $(SKYNET_BUILD_PATH)/skynet.dll
SKYNET_LIBS = -static-libgcc -Wl,-Bstatic -lpthread -Wl,-Bdynamic -lm -lws2_32 -lgdi32
SKYNET_DEFINES = -DNOUSE_JEMALLOC

CFLAGS = -g -O2 -Wall -std=gnu99 -I$(LUA_INC) $(MYCFLAGS)
CFLAGS += -I3rd/lua -Iskynet-src -I$(COMPAT_MINGW_DIR)
CFLAGS += -include $(COMPAT_MINGW_DIR)/compat.h
CFLAGS += -Wno-int-conversion -Wno-incompatible-pointer-types -Wno-pointer-sign -Wno-unused-function
LDFLAGS = -Wl,--export-all-symbols,--out-implib,libskynet.a
SHARED = -fPIC --shared -Wl,--export-all-symbols,--enable-auto-import,--allow-shlib-undefined,--unresolved-symbols=ignore-all
SHARED_BUILD = $(CC) $(CFLAGS) $(SHARED)
COMPAT_LIB = $(COMPAT_MINGW_DIR)/libcompat.a

# lua

LUA_DIR = 3rd/lua
LUA_CFLAGS = -g -O2 -Wall -I. -std=gnu99 -I../../skynet-src
LUA_STATICLIB := 3rd/lua/liblua.a
LUA_DLL ?= 3rd/lua/lua55.dll
LUA_LIBS = -L$(LUA_DIR) -llua55
LUA_INC ?= 3rd/lua

$(LUA_STATICLIB) :
	@echo "Building Lua static library..."
	cd $(LUA_DIR) && $(CC) $(LUA_CFLAGS) -DMAKE_LIB -c onelua.c -o onelua.o
	cd $(LUA_DIR) && $(AR) rcs liblua.a onelua.o

$(LUA_DLL) : $(LUA_STATICLIB)
	@echo "Building Lua DLL..."
	cd $(LUA_DIR) && $(CC) -shared -o lua55.dll onelua.o -Wl,--export-all-symbols,--out-implib,liblua55.a $(SKYNET_LIBS)
	@echo "Lua DLL and import library created successfully"

$(LUA_DIR)/lua.exe : $(LUA_DLL) $(LUA_STATICLIB)
	@echo "Building Lua interpreter..."
	cd $(LUA_DIR) && $(CC) $(LUA_CFLAGS) -c lua.c -o lua.o
	cd $(LUA_DIR) && $(CC) $(LUA_CFLAGS) -o lua.exe lua.o -L. -llua55 $(SKYNET_LIBS)
	cp $(LUA_DLL) $(SKYNET_BUILD_PATH)/

$(LUA_DIR)/luac.exe : $(LUA_DLL) $(LUA_STATICLIB)
	@echo "Building Lua compiler..."
	cd $(LUA_DIR) && $(CC) $(LUA_CFLAGS) -DMAKE_LUAC -c onelua.c -o luac.o
	cd $(LUA_DIR) && $(CC) $(LUA_CFLAGS) -o luac.exe luac.o liblua.a $(SKYNET_LIBS)

$(COMPAT_LIB): $(COMPAT_MINGW_DIR)/compat.c
	@echo "Building compatibility library..."
	$(CC) $(CFLAGS) -c $(COMPAT_MINGW_DIR)/compat.c -o $(COMPAT_MINGW_DIR)/compat.o
	cd $(COMPAT_MINGW_DIR) && $(AR) rcs libcompat.a compat.o
	cd $(COMPAT_MINGW_DIR) && $(RANLIB) libcompat.a

# https : turn on TLS_MODULE to add https support
OPT_MINGW_DIR=D:/Tools/mingw16.2.0_x64/opt

TLS_MODULE=ltls
TLS_LIB=$(OPT_MINGW_DIR)/lib
TLS_INC=$(OPT_MINGW_DIR)/include

# skynet

CSERVICE = snlua logger gate harbor
LUA_CLIB = skynet \
  client \
  bson md5 sproto lpeg $(TLS_MODULE) \
  \

LUA_EX_CLIB = \
  lfs cjson iconv \
  rs232/core mosquitto \
  lcurl zlib lsocket \
  lcrypt qpack \
  \

ICONV_LIBS :=
ifeq ($(PLAT),openwrt)
	ICONV_LIBS := -Bstatic -l:libiconv.a -L$(STAGING_DIR)/usr/lib/libiconv-full-full/lib -I$(STAGING_DIR)/usr/lib/libiconv-full-full/include
else
ifeq ($(PLAT),android)
	ICONV_LIBS := -liconv
else
	LUA_EX_CLIB += enet libmodbus
endif
endif

LUA_CLIB_SKYNET = \
  lua-skynet.c lua-seri.c \
  lua-socket.c \
  lua-mongo.c \
  lua-netpack.c \
  lua-memory.c \
  lua-multicast.c \
  lua-cluster.c \
  lua-crypt.c lsha1.c \
  lua-sharedata.c \
  lua-stm.c \
  lua-debugchannel.c \
  lua-datasheet.c \
  lua-sharetable.c \
  \

SKYNET_SRC = skynet_main.c skynet_handle.c skynet_module.c skynet_mq.c \
  skynet_server.c skynet_start.c skynet_timer.c skynet_error.c \
  skynet_harbor.c skynet_env.c skynet_monitor.c skynet_socket.c socket_server.c \
  mem_info.c malloc_hook.c skynet_daemon.c skynet_log.c

all : core_libs modules tools

.PHONY: core_libs modules tools

core_libs: $(LUA_STATICLIB) $(LUA_DLL) $(SKYNET_DLL)

modules: core_libs \
	$(foreach v, $(CSERVICE), $(CSERVICE_PATH)/$(v).so) \
	$(foreach v, $(LUA_CLIB), $(LUA_CLIB_PATH)/$(v).so) \
	$(foreach v, $(LUA_EX_CLIB), $(LUA_CLIB_PATH)/$(v).so)

tools: core_libs $(LUA_DIR)/lua.exe $(LUA_DIR)/luac.exe $(SKYNET_BUILD_PATH)/skynet.exe

SKYNET_LIB_SRC = $(filter-out skynet_main.c, $(SKYNET_SRC))

$(SKYNET_DLL) : $(foreach v, $(SKYNET_LIB_SRC), skynet-src/$(v)) $(COMPAT_LIB) $(LUA_DLL)
	@echo "Building skynet.dll..."
	$(CC) $(CFLAGS) -shared -o $@ $(foreach v, $(SKYNET_LIB_SRC), skynet-src/$(v)) $(COMPAT_LIB) $(LUA_LIBS) $(SKYNET_INCLUDES) $(SKYNET_LIBS) $(SKYNET_DEFINES) $(LDFLAGS)

$(SKYNET_BUILD_PATH)/skynet.exe : skynet-src/skynet_main.c $(SKYNET_DLL) $(COMPAT_LIB) $(LUA_DLL)
	@echo "Building skynet.exe..."
	$(CC) $(CFLAGS) -o $@ skynet-src/skynet_main.c $(COMPAT_LIB) $(SKYNET_LINK_LIBS) $(LUA_LIBS) $(SKYNET_INCLUDES) $(SKYNET_LIBS) $(SKYNET_DEFINES)
	cp $(LUA_DLL) $(SKYNET_BUILD_PATH)/

$(LUA_CLIB_PATH) :
	mkdir $(LUA_CLIB_PATH)

$(CSERVICE_PATH) :
	mkdir $(CSERVICE_PATH)

$(RS232_CLIB_PATH):
	mkdir $(RS232_CLIB_PATH)

define CSERVICE_TEMP
  $$(CSERVICE_PATH)/$(1).so : service-src/service_$(1).c $$(LUA_DLL) $$(SKYNET_DLL) | $$(CSERVICE_PATH)
	$$(CC) $$(CFLAGS) $$(SHARED) $$< -o $$@ $$(SKYNET_INCLUDES) $$(LUA_LIBS) $$(SKYNET_LINK_LIBS)
endef

$(foreach v, $(CSERVICE), $(eval $(call CSERVICE_TEMP,$(v))))

$(LUA_CLIB_PATH)/skynet.so : $(addprefix lualib-src/,$(LUA_CLIB_SKYNET)) $(SKYNET_DLL) $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) $(addprefix lualib-src/,$(LUA_CLIB_SKYNET)) -o $@ $(SKYNET_INCLUDES) -Iservice-src -Ilualib-src $(SKYNET_LINK_LIBS) $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/bson.so : lualib-src/lua-bson.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) $^ -o $@ $(SKYNET_INCLUDES) $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/md5.so : 3rd/lua-md5/md5.c 3rd/lua-md5/md5lib.c 3rd/lua-md5/compat-5.2.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/lua-md5 -Wno-attributes $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/client.so : lualib-src/lua-clientsocket.c lualib-src/lua-crypt.c lualib-src/lsha1.c $(COMPAT_LIB) $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/ltls.so : lualib-src/ltls.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -Iskynet-src -L$(TLS_LIB) -I$(TLS_INC) $^ -o $@ -lssl -lcrypto $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/sproto.so : lualib-src/sproto/sproto.c lualib-src/sproto/lsproto.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -Ilualib-src/sproto $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/lpeg.so : 3rd/lpeg/lpcap.c 3rd/lpeg/lpcode.c 3rd/lpeg/lpprint.c 3rd/lpeg/lptree.c 3rd/lpeg/lpvm.c 3rd/lpeg/lpcset.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/lpeg $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/lfs.so : 3rd/luafilesystem/src/lfs.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/luafilesystem/src $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/cjson.so : 3rd/cjson/fpconv.c 3rd/cjson/lua_cjson.c 3rd/cjson/strbuf.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/cjson $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/iconv.so : 3rd/iconv/luaiconv.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/iconv $^ -o $@ $(ICONV_LIBS) $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/enet.so : 3rd/lua-enet/enet.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -L$(TLS_LIB) -I$(TLS_INC) -I3rd/enet $^ -o $@ -lenet -lwinmm $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/rs232/core.so : 3rd/librs232/src/rs232.c 3rd/librs232/src/rs232_windows.c 3rd/librs232/bindings/lua/luars232.c $(LUA_DLL) | $(RS232_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/librs232/include $^ -o $@  $(LUA_LIBS) $(SKYNET_LIBS) -DRS232_EXPORT

$(LUA_CLIB_PATH)/libmodbus.so : 3rd/lua-libmodbus/lua-libmodbus.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -L$(TLS_LIB) -I$(TLS_INC) -I3rd/lua-libmodbus $^ -o $@ -lmodbus $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/zlib.so : 3rd/lua-zlib/lua_zlib.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/lua-zlib $^ -o $@  -lz  $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/lsocket.so : 3rd/lsocket/lsocket.c 3rd/lsocket/win_compat.c $(COMPAT_LIB) $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/lsocket $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

$(LUA_CLIB_PATH)/qpack.so : 3rd/lua-qpack/lua_qpack.c 3rd/lua-qpack/qpack/qpack.c $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -I3rd/lua-qpack $^ -o $@ $(LUA_LIBS) $(SKYNET_LIBS)

LUA_CLIB_MQTT_MOSQ = \
	lib/actions.c \
	lib/alias_mosq.c \
	lib/callbacks.c \
	lib/connect.c \
	lib/handle_auth.c \
	lib/handle_connack.c \
	lib/handle_disconnect.c \
	lib/handle_ping.c \
	lib/handle_pubackcomp.c \
	lib/handle_publish.c \
	lib/handle_pubrec.c \
	lib/handle_pubrel.c \
	lib/handle_suback.c \
	lib/handle_unsuback.c \
	lib/helpers.c \
	lib/logging_mosq.c \
	lib/loop.c \
	lib/memory_mosq.c \
	lib/messages_mosq.c \
	lib/misc_mosq.c \
	lib/mosquitto.c \
	lib/net_mosq.c \
	lib/net_mosq_ocsp.c \
	lib/options.c \
	lib/packet_datatypes.c \
	lib/packet_mosq.c \
	lib/property_mosq.c \
	lib/read_handle.c \
	lib/send_connect.c \
	lib/send_disconnect.c \
	lib/send_mosq.c \
	lib/send_publish.c \
	lib/send_subscribe.c \
	lib/send_unsubscribe.c \
	lib/socks_mosq.c \
	lib/srv_mosq.c \
	lib/thread_mosq.c \
	lib/strings_mosq.c \
	lib/time_mosq.c \
	lib/tls_mosq.c \
	lib/utf8_mosq.c \
	lib/util_mosq.c \
	lib/util_topic.c \
	lib/will_mosq.c \
	\

LUA_CLIB_MOSQ = \
	lua-mosquitto.c \
	\

LUA_CLIB_MOSQ_INCLUDES = \
	-I3rd/lua-mosquitto/deps/mosquitto -I3rd/lua-mosquitto/deps/mosquitto/lib -I3rd/lua-mosquitto/deps/mosquitto/include -I3rd/lua-mosquitto -I3rd/lua-mosquitto/deps/mosquitto/deps

$(LUA_CLIB_PATH)/mosquitto.so : $(addprefix 3rd/lua-mosquitto/deps/mosquitto/,$(LUA_CLIB_MQTT_MOSQ)) $(addprefix 3rd/lua-mosquitto/,$(LUA_CLIB_MOSQ)) $(COMPAT_LIB) $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -L$(TLS_LIB) -I$(TLS_INC) $^ -o $@ $(LUA_CLIB_MOSQ_INCLUDES) -DVERSION=\"1.4.12\" -DWITH_TLS -DWITH_TLS_PSK -DLIBMOSQUITTO_STATIC -lssl -lcrypto $(LUA_LIBS) $(SKYNET_LIBS)

LUA_CLIB_LCURL = \
	src/l52util.c \
	src/lceasy.c \
	src/lcerror.c \
	src/lchttppost.c \
	src/lcmime.c \
	src/lcmulti.c \
	src/lcshare.c \
	src/lcurlapi.c \
	src/lcurl.c \
	src/lcutils.c \
	\

$(LUA_CLIB_PATH)/lcurl.so : $(addprefix 3rd/curl/,$(LUA_CLIB_LCURL)) $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -L$(TLS_LIB) -I$(TLS_INC) $^ -o $@ -I3rd/curl/src -DPTHREADS -DBUILDING_LIBCURL -lcurl $(LUA_LIBS) $(SKYNET_LIBS)

LUA_CLIB_LCRYPT = \
	src/aes.c \
	src/b64.c \
	src/crc.c \
	src/des.c \
	src/dh.c \
	src/hex.c \
	src/hmac.c \
	src/hmac_ex.c \
	src/lcrypt.c \
	src/lsys.c \
	src/rc.c \
	src/rsa.c \
	src/sha.c \
	src/sm.c \
	src/url.c \
	src/uuid.c

$(LUA_CLIB_PATH)/lcrypt.so : $(addprefix 3rd/lcrypt/,$(LUA_CLIB_LCRYPT)) $(LUA_DLL) | $(LUA_CLIB_PATH)
	$(SHARED_BUILD) -L$(TLS_LIB) -I$(TLS_INC) $^ -o $@ -I3rd/lcrypt/src -DPTHREADS -lcrypto $(LUA_LIBS) $(SKYNET_LIBS)

.PHONY: clean cleanall core_libs modules tools

clean :
	rm -f $(SKYNET_BUILD_PATH)/skynet.* $(SKYNET_BUILD_PATH)/lua*.dll $(SKYNET_BUILD_PATH)/*.a
	rm -f $(COMPAT_LIB) $(COMPAT_MINGW_DIR)/*.o
	rm -f $(CSERVICE_PATH)/*.so $(LUA_CLIB_PATH)/*.so
	rm -f $(RS232_CLIB_PATH)/*.so
	rm -f $(LUA_DIR)/*.a

cleanall: clean
	rm -f $(LUA_STATICLIB)
	rm -f $(LUA_DIR)/*.exe $(LUA_DIR)/*.dll $(LUA_DIR)/*.a $(LUA_DIR)/*.o
