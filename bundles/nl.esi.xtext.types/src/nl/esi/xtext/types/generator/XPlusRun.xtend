/**
 * Copyright (c) 2024, 2026 TNO-ESI
 *
 * This program and the accompanying materials are made
 * available under the terms of the Eclipse Public License 2.0
 * which is available at https://www.eclipse.org/legal/epl-2.0/
 *
 * SPDX-License-Identifier: EPL-2.0
 */
package nl.esi.xtext.types.generator

import java.io.PrintStream
import java.util.ArrayList
import java.util.List
import nl.esi.xtext.common.lang.reporting.StatusReport
import nl.esi.xtext.common.lang.reporting.StatusReportCollector
import org.eclipse.xtext.generator.JavaIoFileSystemAccess

/**
 * The state of a single {@link XPlusMain} run: its own report collector, file system access
 * and output sinks. Nothing in here is shared between runs.
 */
class XPlusRun {
	public final StatusReportCollector reporting
	public final JavaIoFileSystemAccess fileAccess
	public final PrintStream out
	public final PrintStream err

	new(StatusReportCollector reporting, JavaIoFileSystemAccess fileAccess, PrintStream out, PrintStream err) {
		this.reporting = reporting
		this.fileAccess = fileAccess
		this.out = out
		this.err = err
	}

	/** Prints a line to the output sink of this run. */
	def void info(String message) {
		out.println(message)
	}

	/** Prints a line to the error sink of this run. */
	def void error(String message) {
		err.println(message)
	}

	/** A snapshot of the reports collected during this run. */
	def List<StatusReport> getReports() {
		new ArrayList<StatusReport>(reporting.reports)
	}

	def newContext() {
		new CmdLineContext(reporting, out, err)
	}
}
