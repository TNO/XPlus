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
import nl.esi.xtext.common.lang.reporting.IStatusReporting
import org.eclipse.xtext.generator.IGeneratorContext
import org.eclipse.xtext.util.CancelIndicator

class CmdLineContext implements IGeneratorContext {

	final static String context = "CMD_LINE"

	/** Per-run status reporting; generators/extensions should report here. May be null for legacy callers. */
	public IStatusReporting statusReporting
	/** Per-run output sinks; generators/extensions should print here instead of System.out/err. */
	public PrintStream out = System.out
	public PrintStream err = System.err

	new() {
	}

	new(IStatusReporting statusReporting, PrintStream out, PrintStream err) {
		this.statusReporting = statusReporting
		this.out = out
		this.err = err
	}

	def String getContextString() {
		context
	}

	override getCancelIndicator() {
		CancelIndicator.NullImpl
	}
}
