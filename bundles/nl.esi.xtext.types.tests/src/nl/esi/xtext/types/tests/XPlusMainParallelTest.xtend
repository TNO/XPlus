/**
 * Copyright (c) 2024, 2026 TNO-ESI
 *
 * This program and the accompanying materials are made
 * available under the terms of the Eclipse Public License 2.0
 * which is available at https://www.eclipse.org/legal/epl-2.0/
 *
 * SPDX-License-Identifier: EPL-2.0
 */
package nl.esi.xtext.types.tests

import com.google.inject.Guice
import com.google.inject.util.Modules
import java.io.ByteArrayOutputStream
import java.io.PrintStream
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path
import java.util.ArrayList
import java.util.concurrent.Callable
import java.util.concurrent.CyclicBarrier
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import nl.esi.xtext.common.lang.reporting.StatusReportHelper
import nl.esi.xtext.types.TypesRuntimeModule
import nl.esi.xtext.types.TypesStandaloneSetup
import nl.esi.xtext.types.generator.CmdLineContext
import nl.esi.xtext.types.generator.XPlusFileSystemAccess
import nl.esi.xtext.types.generator.XPlusMain
import org.eclipse.emf.ecore.resource.Resource
import org.eclipse.xtext.generator.AbstractGenerator
import org.eclipse.xtext.generator.IFileSystemAccess2
import org.eclipse.xtext.generator.IGenerator2
import org.eclipse.xtext.generator.IGeneratorContext
import org.junit.jupiter.api.Assertions
import org.junit.jupiter.api.Test

/**
 * Runs {@link XPlusMain#generate} concurrently and checks that runs do not influence each other.
 */
class XPlusMainParallelTest {

	static val RUNS = 8

	/** Generator that writes a run specific marker to src-gen and xplus-gen and reports/prints through the run context. */
	static class MarkerGenerator extends AbstractGenerator {
		override doGenerate(Resource input, IFileSystemAccess2 fsa, IGeneratorContext context) {
			val marker = input.URI.trimFileExtension.lastSegment
			fsa.generateFile("marker.txt", marker)
			fsa.generateFile("marker.txt", XPlusFileSystemAccess.XPLUS_OUTPUT_ID, marker)
			val ctx = context as CmdLineContext
			ctx.statusReporting.addReport(StatusReportHelper.infoReport("report of " + marker, emptyList))
			ctx.out.println("generated " + marker)
		}
	}

	@Test
	def void outputConfigurationIsCreatedPerRun() {
		val a = XPlusFileSystemAccess.createXPlusOutputConf("/tmp/a/src-gen")
		val b = XPlusFileSystemAccess.createXPlusOutputConf("/tmp/b/src-gen")
		Assertions.assertNotSame(a, b)
		Assertions.assertEquals(XPlusFileSystemAccess.XPLUS_OUTPUT_ID, a.name)
		Assertions.assertTrue(a.outputDirectory.replace('\\', '/').endsWith("/tmp/a/xplus-gen"), a.outputDirectory)
		Assertions.assertTrue(b.outputDirectory.replace('\\', '/').endsWith("/tmp/b/xplus-gen"), b.outputDirectory)
	}

	@Test
	def void parallelGenerateKeepsRunsSeparate() {
		TypesStandaloneSetup.doSetup()
		val injector = Guice.createInjector(
			Modules.override(new TypesRuntimeModule).with[binder|binder.bind(IGenerator2).to(MarkerGenerator)])
		val main = injector.getInstance(XPlusMain)

		val root = Files.createTempDirectory("xplus-parallel")
		val barrier = new CyclicBarrier(RUNS)
		val pool = Executors.newFixedThreadPool(RUNS)
		try {
			val tasks = new ArrayList<Callable<Void>>
			for (i : 0 ..< RUNS) {
				val Callable<Void> task = [
					val Path dir = Files.createDirectories(root.resolve("run" + i))
					val project = dir.resolve("marker" + i + "X.types")
					Files.writeString(project, '''record R«i» { string data }''')
					val outDir = dir.resolve("out").resolve("src-gen")
					val bytes = new ByteArrayOutputStream
					val out = new PrintStream(bytes, true, StandardCharsets.UTF_8)
					barrier.await(30, TimeUnit.SECONDS)
					val report = main.generate(project.toString, outDir.toString, true, out, out)
					Assertions.assertFalse(report.error, '''run «i»: «StatusReportHelper.toJson(report)»''')

					val marker = "marker" + i + "X"
					// per-run output sink
					val printed = bytes.toString(StandardCharsets.UTF_8)
					Assertions.assertTrue(printed.contains("generated " + marker), printed)
					for (j : 0 ..< RUNS)
						if (j != i)
							Assertions.assertFalse(printed.contains("marker" + j + "X"), printed)

					// report/StatusReport.json holds only own reports
					val json = Files.readString(outDir.resolve("report").resolve("StatusReport.json"))
					Assertions.assertTrue(json.contains("report of " + marker), json)
					for (j : 0 ..< RUNS)
						if (j != i)
							Assertions.assertFalse(json.contains("marker" + j + "X"), json)
					Assertions.assertEquals(1, json.split("report of ").length - 1, json)

					// generated output ends up in own folders
					Assertions.assertEquals(marker, Files.readString(outDir.resolve("marker.txt")))
					val xplusGen = outDir.parent.resolve("xplus-gen").resolve("marker.txt")
					Assertions.assertEquals(marker, Files.readString(xplusGen))
					return null
				]
				tasks.add(task)
			}
			for (future : pool.invokeAll(tasks)) {
				future.get(60, TimeUnit.SECONDS)
			}
		} finally {
			pool.shutdownNow
		}
	}
}
