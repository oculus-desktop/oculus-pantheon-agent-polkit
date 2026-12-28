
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
xvfb-run -a dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs

%files -f io.elementary.desktop.agent-polkit.lang
%license COPYING
%{_userunitdir}/io.elementary.desktop.agent-polkit.service
%{_libexecdir}/policykit-1-pantheon/
%{_datadir}/applications/io.elementary.desktop.agent-polkit.desktop
%{_metainfodir}/io.elementary.desktop.agent-polkit.metainfo.xml

%changelog
%autochangelog
