
Name:           oculus-pantheon-agent-polkit
Version:        27.0
Release:        %autorelease -b 10
Summary:        Password prompts for administrative actions
License:        LGPL-2.1-or-later AND GPL-3.0-or-later
URL:            https://github.com/oculus-desktop/oculus-pantheon-agent-polkit
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  meson
BuildRequires:  xorg-x11-server-Xvfb
BuildRequires:  dbus-daemon
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  sassc
BuildRequires:  git
BuildRequires:  pkgconfig(gcr-4)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(granite-7)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(libadwaita-1)
BuildRequires:  pkgconfig(pantheon-wayland-1)
BuildRequires:  pkgconfig(polkit-agent-1)
BuildRequires:  pkgconfig(polkit-gobject-1)
BuildRequires:  pkgconfig(systemd)
BuildRequires:  systemd-rpm-macros

%description
The PolicyKit agent that asks for a password when an app needs administrator
rights.

It originated at elementary OS
(https://github.com/elementary/pantheon-agent-polkit) and is now maintained by
Oculus Desktop.

%prep
%autosetup

%build
%meson 
%meson_build

%install
%meson_install
%find_lang io.elementary.desktop.agent-polkit

%check
# as the repositories' CI runs them: a virtual X display, no accessibility bus, software rendering
export LANG=C.UTF-8 NO_AT_BRIDGE=1 GTK_A11Y=none GSK_RENDERER=cairo GSETTINGS_BACKEND=memory GDK_BACKEND=x11
export XDG_RUNTIME_DIR="$(mktemp -d)"
xvfb-run -a -s '-screen 0 1280x800x24' dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs --timeout-multiplier 3

%post
%systemd_user_post io.elementary.desktop.agent-polkit.service

%preun
%systemd_user_preun io.elementary.desktop.agent-polkit.service

%postun
%systemd_user_postun io.elementary.desktop.agent-polkit.service

%files -f io.elementary.desktop.agent-polkit.lang
%license COPYING
%{_userunitdir}/io.elementary.desktop.agent-polkit.service
%{_libexecdir}/policykit-1-pantheon/
%{_datadir}/applications/io.elementary.desktop.agent-polkit.desktop
%{_metainfodir}/io.elementary.desktop.agent-polkit.metainfo.xml

%changelog
%autochangelog
