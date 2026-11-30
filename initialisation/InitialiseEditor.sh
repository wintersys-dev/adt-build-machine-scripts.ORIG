#!/bin/sh
#: Name:        InitialiseEditor.sh
#: Purpose:     Provisions the ADT custom Vim configuration (/root/.vimrc-adt) and registers shell aliases in /root/.bashrc.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseEditor.sh [-h|--help]
#:
#: Parameters:
#:   None
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - External binaries: echo, grep, cut, cat, pwd
#:
#: Exit Codes:
#:   0          Custom Vim configuration initialised cleanly or already present
#:   1          Layout faults or missing build-machine configuration
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
####################################################################################
set -x
# Exit immediately if any command exits with a non-zero status
set -e

# Render self-extracting help documentation when -h or --help is supplied
if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        /usr/bin/grep '^#:' "$0" | /usr/bin/cut -c 4-
        exit 0
fi

# Resolve the build-machine toolkit root directory from the server tracking file
if [ -r /home/buildhome.dat ]
then
        BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
else
        /bin/echo "Build root configuration file missing at /home/buildhome.dat" >&2
        exit 1
fi

# Verify BUILD_HOME is set and points to a valid directory
if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
        /bin/echo "Build-machine toolkit root directory not found at ${BUILD_HOME}" >&2
        exit 1
fi

if [ "$(/usr/bin/pwd)" != "${BUILD_HOME}" ]
then
        cd "${BUILD_HOME}"
fi

#status () {
#        "${BUILD_HOME}/helpers/services/LogStatusMessages.sh" "${1}"
#}

vimrc_file="/root/.vimrc-adt"
bashrc_file="/root/.bashrc"

if [ ! -f "${vimrc_file}" ]
then
      #  status "Creating custom ADT Vim configuration at ${vimrc_file}"
      /bin/echo "Creating custom ADT Vim configuration at ${vimrc_file}"

        /bin/cat << 'EOF' > "${vimrc_file}"
color elflord
set clipboard=unnamedplus
set mouse=r
syntax on
filetype indent on
set smartindent
set fo-=or
autocmd BufRead,BufWritePre *.sh normal gg=G
EOF

        if [ ! -f "${bashrc_file}" ] || ! /bin/grep -q "alias vim='/usr/bin/vim -u ${vimrc_file}'" "${bashrc_file}"
        then
                /bin/echo "alias vim='/usr/bin/vim -u ${vimrc_file}'" >> "${bashrc_file}"
        fi

        if [ ! -f "${bashrc_file}" ] || ! /bin/grep -q "alias vi='/usr/bin/vi -u ${vimrc_file}'" "${bashrc_file}"
        then
                /bin/echo "alias vi='/usr/bin/vi -u ${vimrc_file}'" >> "${bashrc_file}"
        fi
else
        status "Custom ADT Vim configuration already present at ${vimrc_file}, skipping"
        /bin/echo "Custom ADT Vim configuration already present at ${vimrc_file}, skipping"
fi

exit 0
