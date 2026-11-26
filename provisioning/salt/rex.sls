{% if grains.get('os') == 'Ubuntu' and grains.get('osarch') in ['amd64', 'arm64'] %}
rex-ca-certificates:
  pkg.installed:
    - name: ca-certificates

rex-keyring:
  file.managed:
    - name: /etc/apt/keyrings/rex-archive-keyring.gpg
    - source: https://pkgs.superlogical.com/rex/keys/rex-archive-keyring.gpg
    - skip_verify: true
    - makedirs: true
    - dir_mode: '0755'
    - user: root
    - group: root
    - mode: '0644'
    - require:
      - pkg: rex-ca-certificates

rex-repository:
  file.managed:
    - name: /etc/apt/sources.list.d/rex.sources
    - contents: |
        Types: deb
        URIs: https://pkgs.superlogical.com/rex/apt
        Suites: preview
        Components: main
        Architectures: {{ grains['osarch'] }}
        Signed-By: /etc/apt/keyrings/rex-archive-keyring.gpg
    - user: root
    - group: root
    - mode: '0644'
    - require:
      - file: rex-keyring

# Ubuntu also ships an unrelated Perl automation tool named rex.
rex-apt-pin:
  file.managed:
    - name: /etc/apt/preferences.d/rex
    - contents: |
        Package: rex
        Pin: origin pkgs.superlogical.com
        Pin-Priority: 1001

        Package: rex
        Pin: release *
        Pin-Priority: -1
    - user: root
    - group: root
    - mode: '0644'

rex-install:
  pkg.installed:
    - name: rex
    - refresh: true
    - require:
      - file: rex-repository
      - file: rex-apt-pin

{% set account = pillar['dotfiles']['user'] %}
{% set runtime_dir = '/run/user/' ~ salt['user.info'](account)['uid'] %}
rex-user-linger:
  cmd.run:
    - name: {{ ('loginctl enable-linger ' ~ (account | quote)) | yaml_dquote }}
    - unless: {{ ('loginctl show-user --property=Linger --value ' ~ (account | quote) ~ ' | grep -qx yes') | yaml_dquote }}
    - require:
      - pkg: rex-install

rex-personal-server:
  cmd.run:
    - name: /usr/bin/rex server install
    - runas: {{ account | yaml_dquote }}
    - env:
      - XDG_RUNTIME_DIR: {{ runtime_dir | yaml_dquote }}
      - DBUS_SESSION_BUS_ADDRESS: {{ ('unix:path=' ~ runtime_dir ~ '/bus') | yaml_dquote }}
    - unless: systemctl --user is-enabled --quiet rex.socket && systemctl --user is-active --quiet rex.socket
    - retry:
        attempts: 3
        interval: 2
    - require:
      - cmd: rex-user-linger
{% endif %}
