# Built only for `meson test`
src = meson.project_source_root() / 'src'

# The real polkit agent library starts the system's privileged helper, so FakePolkitAgent.vala stands in for it
test_deps = [
    dependency('gcr-4'),
    dependency('gio-2.0'),
    dependency('glib-2.0'),
    dependency('gobject-2.0'),
    dependency('granite-7'),
    dependency('gtk4'),
    dependency('libadwaita-1'),
    dependency('polkit-gobject-1'),
    dependency('pantheon-wayland-1'),
    meson.get_compiler('vala').find_library('posix')
]
test_c_args = ['-DGCR_API_SUBJECT_TO_CHANGE']

test('polkit', executable(
    'test-polkit',
    'PolkitTest.vala',
    'Common.vala',
    'FakePolkitAgent.vala',
    src / 'Agent.vala',
    src / 'FamilyAsk.vala',
    src / 'PolkitDialog.vala',
    src / 'PortalDialog.vala',
    dependencies: test_deps,
    c_args: test_c_args,
    build_by_default: false,
))

test('keyring-prompt', executable(
    'test-keyring-prompt',
    'GcrTest.vala',
    'Common.vala',
    src / 'GcrAgent.vala',
    src / 'GcrConfirmDialog.vala',
    src / 'GcrPasswordDialog.vala',
    src / 'GcrPrompt.vala',
    dependencies: test_deps,
    c_args: test_c_args,
    build_by_default: false,
))
