package com.codingshuttle.distributed_lovable.workspace_service.service.impl;

import com.codingshuttle.distributed_lovable.common_lib.error.BadRequestException;
import com.codingshuttle.distributed_lovable.workspace_service.dto.project.DeployResponse;
import com.codingshuttle.distributed_lovable.workspace_service.entity.ProjectFile;
import com.codingshuttle.distributed_lovable.workspace_service.repository.ProjectFileRepository;
import com.codingshuttle.distributed_lovable.workspace_service.service.DeploymentService;
import io.minio.GetObjectArgs;
import io.minio.MinioClient;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Service;

import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

@Service
@ConditionalOnProperty(name = "app.preview.mode", havingValue = "local")
@RequiredArgsConstructor
@Slf4j
public class LocalDeploymentServiceImpl implements DeploymentService {

    private static final String BUCKET_NAME = "projects";
    private static final String LOCAL_HOST = "127.0.0.1";
    private static final Pattern VITE_PORT_PATTERN =
            Pattern.compile("Local:\\s+http://[^:]+:(\\d+)");

    private final MinioClient minioClient;
    private final ProjectFileRepository projectFileRepository;
    private final StringRedisTemplate redisTemplate;

    private final ConcurrentHashMap<String, Process> runningProcesses = new ConcurrentHashMap<>();

    @Value("${app.preview.domain}")
    private String baseDomain;

    @Value("${app.preview.proxy-port}")
    private String proxyPort;

    @Value("${app.preview.local-work-dir:./local/preview-workspaces}")
    private String workDirBase;

    @Override
    public DeployResponse deploy(Long projectId) {
        return start(projectId, false);
    }

    @Override
    public DeployResponse publish(Long projectId) {
        return start(projectId, true);
    }

    private synchronized DeployResponse start(Long projectId, boolean publish) {
        String domain = (publish ? "published-" : "project-") + projectId + "." + baseDomain;
        String formattedUrl = proxyPort.equals("80")
                ? "http://" + domain
                : "http://" + domain + ":" + proxyPort;

        try {
            Path projectDir = Files.createDirectories(Path.of(workDirBase)).resolve(projectId.toString()).toAbsolutePath();
            if (publish) {
                projectDir = Files.createTempDirectory(Path.of(workDirBase), "publish-" + projectId + "-");
            }
            Files.createDirectories(projectDir);
            syncProjectFiles(projectId, projectDir);

            if (!Files.exists(projectDir.resolve("package.json"))) {
                throw new BadRequestException("No package.json in project — generate app files with AI chat first.");
            }

            int port;
            try (var socket = new java.net.ServerSocket(0, 1, java.net.InetAddress.getLoopbackAddress())) {
                port = socket.getLocalPort();
            }
            Process process = startViteDevServer(projectDir, port, publish);
            redisTemplate.opsForValue().set("route:" + domain, LOCAL_HOST + ":" + port);
            Process previous = runningProcesses.put(domain, process);
            if (previous != null) stopProcess(previous);
            log.info("Local preview ready: {} -> 127.0.0.1:{}", formattedUrl, port);

            return new DeployResponse(formattedUrl);
        } catch (BadRequestException e) {
            throw e;
        } catch (Exception e) {
            log.error("Local deployment failed for project {}", projectId, e);
            throw new BadRequestException("Local preview failed: " + e.getMessage());
        }
    }

    private void syncProjectFiles(Long projectId, Path projectDir) throws Exception {
        List<ProjectFile> files = projectFileRepository.findByProjectId(projectId);
        if (files.isEmpty()) {
            throw new BadRequestException("Project has no files yet. Use AI chat to generate the app first.");
        }

        for (ProjectFile file : files) {
            Path target = projectDir.resolve(file.getPath());
            if (Path.of(file.getPath()).isAbsolute() || !target.normalize().startsWith(projectDir.normalize())) {
                throw new BadRequestException("Invalid file path: " + file.getPath());
            }
            Files.createDirectories(target.getParent() != null ? target.getParent() : projectDir);

            try (InputStream is = minioClient.getObject(
                    GetObjectArgs.builder()
                            .bucket(BUCKET_NAME)
                            .object(file.getMinioObjectKey())
                            .build())) {
                Files.write(target, is.readAllBytes());
            }
        }
        log.info("Synced {} files to {}", files.size(), projectDir);
    }

    private Process startViteDevServer(Path projectDir, int port, boolean publish) throws Exception {
        runCommand(projectDir, 180, "npm", "install", "--no-audit", "--no-fund");
        if (publish) runCommand(projectDir, 180, "npm", "run", "build");

        Path logFile = projectDir.resolve("preview-dev.log");
        Files.writeString(logFile, "");

        Process devProcess = new ProcessBuilder(
                "npm", "exec", "--", "vite", publish ? "preview" : "dev", "--host", LOCAL_HOST, "--port", String.valueOf(port), "--strictPort"
        )
                .directory(projectDir.toFile())
                .redirectError(logFile.toFile())
                .redirectOutput(logFile.toFile())
                .start();



        for (int i = 0; i < 15; i++) {
            Thread.sleep(1000);
            if (!devProcess.isAlive()) {
                throw new BadRequestException(
                        "Preview server exited. Check " + logFile);
            }
            int detected = readVitePortFromLog(logFile, port);
            if (detected > 0 && isPortServing(detected)) {
                return devProcess;
            }
        }

        stopProcess(devProcess);
        throw new BadRequestException("Preview server did not start in time. Check " + logFile);
    }

    private int readVitePortFromLog(Path logFile, int defaultPort) throws Exception {
        if (!Files.exists(logFile)) {
            return defaultPort;
        }
        String log = Files.readString(logFile);
        Matcher matcher = VITE_PORT_PATTERN.matcher(log);
        if (matcher.find()) {
            return Integer.parseInt(matcher.group(1));
        }
        return defaultPort;
    }

    private boolean isPortServing(int port) {
        try {
            Process curl = new ProcessBuilder("curl", "-sf", "-o", "/dev/null",
                    "http://127.0.0.1:" + port + "/")
                    .start();
            return curl.waitFor(3, TimeUnit.SECONDS) && curl.exitValue() == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private void stopProcess(Process process) {
        process.descendants().forEach(ProcessHandle::destroy);
        process.destroy();
    }

    private void runCommand(Path dir, int timeoutSeconds, String... command) throws Exception {
        Process process = new ProcessBuilder(command)
                .directory(dir.toFile())
                .redirectError(ProcessBuilder.Redirect.INHERIT)
                .redirectOutput(ProcessBuilder.Redirect.INHERIT)
                .start();

        if (!process.waitFor(timeoutSeconds, TimeUnit.SECONDS)) {
            process.destroyForcibly();
            throw new BadRequestException("Command timed out: " + String.join(" ", command));
        }
        if (process.exitValue() != 0) {
            throw new BadRequestException("Command failed: " + String.join(" ", command));
        }
    }
}
