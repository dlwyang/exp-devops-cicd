# Jenkins with Python and the pipeline plugins pre-installed, setup wizard skipped.
# Local learning only: security is off.
FROM jenkins/jenkins:lts
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 python3-venv \
 && rm -rf /var/lib/apt/lists/*
USER jenkins
RUN git config --global --add safe.directory '*'   # allow cloning the mounted /repo
RUN jenkins-plugin-cli --plugins workflow-aggregator git pipeline-stage-view
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Dhudson.plugins.git.GitSCM.ALLOW_LOCAL_CHECKOUT=true"
